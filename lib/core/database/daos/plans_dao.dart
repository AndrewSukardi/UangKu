import 'package:drift/drift.dart';

import '../app_database.dart';
import '../card_billing.dart';
import '../wallet_funds.dart';
import '../tables.dart';
// Run build_runner after adding this file: part 'plans_dao.g.dart' is generated.
part 'plans_dao.g.dart';

/// Loans (hutang / piutang) and credit card installments, one concept:
/// a plan with monthly rows. Money moves through Transactions that carry planPaymentId.
/// Replaces LoansDao and the installment half of CreditCardsDao.
@DriftAccessor(tables: [PaymentPlans, PlanPayments, Transactions, Wallets])
class PlansDao extends DatabaseAccessor<AppDatabase> with _$PlansDaoMixin {
  PlansDao(super.attachedDatabase);

  // ------------------------------------------------------------------ create
  /// [lines] comes from buildSchedule() (or edit it by hand before saving).
  Future<int> createPlan({
    required String name,
    required PlanKind kind,
    required String currency,
    required int principalMinor,
    required DateTime startDate,
    required List<InstallmentLine> lines,
    int? walletId, // card wallet for cardInstallment
    int? categoryId,
    String? counterparty,
    int interestRateBp = 0,
    int adminFeeMinor = 0,
    String? note,
  }) {
    if (lines.isEmpty) throw ArgumentError('schedule is empty');
    if (lines.fold<int>(0, (s, l) => s + l.principal) != principalMinor) {
      throw ArgumentError('principal parts must add up to the amount');
    }
    if (kind == PlanKind.cardInstallment && walletId == null) {
      throw ArgumentError('card installments need the card wallet');
    }
    String ymd(DateTime d) => toDbLocal(d).substring(0, 10);
    return transaction(() async {
      final planId = await into(paymentPlans).insert(
        PaymentPlansCompanion.insert(
          name: name,
          kind: kind,
          currency: currency,
          principalMinor: principalMinor,
          termMonths: lines.length,
          startDate: ymd(startDate),
          walletId: Value(walletId),
          categoryId: Value(categoryId),
          counterparty: Value(counterparty),
          interestRateBp: Value(interestRateBp),
          adminFeeMinor: Value(adminFeeMinor),
          note: Value(note),
        ),
      );
      await batch(
        (b) => b.insertAll(planPayments, [
          for (final l in lines)
            PlanPaymentsCompanion.insert(
              planId: planId,
              seq: l.seq,
              dueDate: l.chargeDate,
              principalMinor: l.principal,
              interestMinor: Value(l.interest),
              feeMinor: Value(l.fee),
              totalMinor: l.total,
            ),
        ]),
      );
      return planId;
    });
  }

  /// Loan money moving at the start: debt = you receive (income), receivable = you lend (expense).
  Future<int> recordDisbursement({
    required int planId,
    required int walletId,
    required DateTime date,
  }) async {
    final plan = await _plan(planId);
    if (plan.kind == PlanKind.cardInstallment) {
      throw ArgumentError('card installments have no disbursement');
    }
    return attachedDatabase.transactionsDao.addEntry(
      type: plan.kind == PlanKind.debt ? TxType.income : TxType.expense,
      walletId: walletId,
      amountMinor: plan.principalMinor,
      occurredAt: date,
      categoryId: plan.categoryId,
      note: plan.name,
      planId: planId,
    );
  }

  // ---------------------------------------------------------------- payments
  /// Pay one monthly row. [walletId] defaults to the plan's wallet, [amountMinor] to the
  /// full row (pass less for a partial payment: the row stays unpaid until the sum reaches it).
  Future<int> recordPayment({
    required int paymentId,
    int? walletId,
    int? amountMinor,
    DateTime? paidAt,
    String? note,
  }) {
    return transaction(() async {
      final pay = await (select(
        planPayments,
      )..where((t) => t.id.equals(paymentId))).getSingle();
      final plan = await _plan(pay.planId);
      final wallet = walletId ?? plan.walletId;
      if (wallet == null) {
        throw ArgumentError('pick the wallet the payment comes from');
      }
      return attachedDatabase.transactionsDao.addEntry(
        type: plan.kind == PlanKind.receivable ? TxType.income : TxType.expense,
        walletId: wallet,
        amountMinor: amountMinor ?? pay.totalMinor,
        occurredAt: paidAt ?? DateTime.now(),
        categoryId: plan.categoryId,
        note: note ?? '${plan.name} ${pay.seq}/${plan.termMonths}',
        planId: plan.id,
        planPaymentId: pay.id,
      );
    });
  }

  Future<void> skipAutomaticPayment(int paymentId) =>
      (update(planPayments)..where((p) => p.id.equals(paymentId))).write(
        const PlanPaymentsCompanion(skipAutomaticPosting: Value(true)),
      );

  /// Card installments are charged by the bank on their own: post every row whose due date
  /// has arrived as an expense on the card (once). Call on app start / resume.
  /// Loans are never auto-posted, you pay those yourself with recordPayment().
  Future<int> postDueCardPayments({int? onlyPlanId}) {
    return transaction(() async {
      final due = await customSelect(
        'SELECT p.id AS payment_id, p.due_date, pl.wallet_id FROM plan_payments p '
        "JOIN payment_plans pl ON pl.id = p.plan_id AND pl.kind = 'card_installment' "
        'AND pl.is_cancelled = 0 '
        "WHERE p.due_date <= date('now','localtime') "
        'AND p.skip_automatic_posting = 0 '
        'AND NOT EXISTS (SELECT 1 FROM transactions t WHERE t.plan_payment_id = p.id) '
        "${onlyPlanId == null ? '' : 'AND pl.id = ? '}ORDER BY p.due_date, p.seq",
        variables: [if (onlyPlanId != null) Variable.withInt(onlyPlanId)],
      ).get();
      var posted = 0;
      for (final r in due) {
        try {
          await attachedDatabase.checkedWalletWrite(
            {r.read<int>('wallet_id')},
            () => recordPayment(
              paymentId: r.read<int>('payment_id'),
              paidAt: DateTime.parse(r.read<String>('due_date')),
            ),
          );
          posted++;
        } on WalletWarningException {
          if (onlyPlanId != null) rethrow;
          // Retry automatic charges when enough credit becomes available.
        }
      }
      return posted;
    });
  }

  /// Keeps what was already paid, removes the months that have no transaction.
  Future<void> cancelPlan(int planId) {
    return transaction(() async {
      await customUpdate(
        'DELETE FROM plan_payments WHERE plan_id = ? AND NOT EXISTS '
        '(SELECT 1 FROM transactions t WHERE t.plan_payment_id = plan_payments.id)',
        variables: [Variable.withInt(planId)],
        updates: {planPayments},
      );
      await (update(paymentPlans)..where((t) => t.id.equals(planId))).write(
        const PaymentPlansCompanion(isCancelled: Value(true)),
      );
    });
  }

  Future<void> recordLoanRepayments({
    required PlanKind kind,
    required Map<int, int> amounts,
    required Map<String, int> walletIds,
    required DateTime occurredAt,
    required bool settleAll,
  }) => transaction(() async {
    final entry = LoanEntryKind.forPlan(kind, repayment: true);
    if (entry == null || amounts.isEmpty || amounts.values.any((n) => n <= 0)) {
      throw ArgumentError('Enter a positive loan repayment.');
    }
    final rows = await customSelect(
      'SELECT p.id AS plan_id, p.counterparty, p.currency, s.payment_id, '
      's.remaining_minor FROM payment_plans p '
      'JOIN v_plan_payment_status s ON s.plan_id = p.id '
      'WHERE p.kind = ? AND p.is_cancelled = 0 AND s.remaining_minor > 0 '
      'ORDER BY p.id, s.seq',
      variables: [Variable.withString(kind.sql)],
    ).get();
    final outstanding = <int, int>{};
    for (final row in rows) {
      final id = row.read<int>('plan_id');
      outstanding[id] =
          (outstanding[id] ?? 0) + row.read<int>('remaining_minor');
    }
    if (settleAll &&
        (outstanding.length != amounts.length ||
            outstanding.entries.any(
              (item) => amounts[item.key] != item.value,
            ))) {
      throw StateError(
        'Loan balances changed. Reopen the payment to review them.',
      );
    }
    for (final item in amounts.entries) {
      if (item.value > (outstanding[item.key] ?? 0)) {
        throw StateError('A payment exceeds the current outstanding balance.');
      }
    }

    final selectedRows = rows.where(
      (row) => amounts.containsKey(row.read<int>('plan_id')),
    );
    for (final code
        in selectedRows.map((row) => row.read<String>('currency')).toSet()) {
      final walletId = walletIds[code];
      final wallet = walletId == null
          ? null
          : await (select(
              wallets,
            )..where((w) => w.id.equals(walletId))).getSingleOrNull();
      if (wallet == null ||
          wallet.isArchived ||
          wallet.currency != code ||
          wallet.type == WalletType.creditCard) {
        throw StateError('Choose an active $code wallet for the repayment.');
      }
    }

    final categoryId = await attachedDatabase.categoriesDao.loanCategoryId(
      entry,
    );
    final remaining = Map.of(amounts);
    for (final row in selectedRows) {
      final id = row.read<int>('plan_id');
      final amount = remaining[id]!.clamp(0, row.read<int>('remaining_minor'));
      if (amount == 0) continue;
      final person = row.readNullable<String>('counterparty')?.trim();
      await attachedDatabase.transactionsDao.addEntry(
        type: kind == PlanKind.debt ? TxType.expense : TxType.income,
        walletId: walletIds[row.read<String>('currency')]!,
        amountMinor: amount,
        occurredAt: occurredAt,
        categoryId: categoryId,
        note: person == null || person.isEmpty
            ? entry.categoryName
            : entry.title(person),
        planId: id,
        planPaymentId: row.read<int>('payment_id'),
      );
      remaining[id] = remaining[id]! - amount;
    }
  });

  Future<void> deleteLoan(int id) => transaction(() async {
    await _editableLoan(id);
    await customUpdate(
      'DELETE FROM transactions WHERE plan_id = ? OR plan_payment_id IN '
      '(SELECT id FROM plan_payments WHERE plan_id = ?)',
      variables: [Variable.withInt(id), Variable.withInt(id)],
      updates: {transactions},
      updateKind: UpdateKind.delete,
    );
    await (delete(paymentPlans)..where((p) => p.id.equals(id))).go();
  });

  Future<void> renameLoan(int id, String? counterparty) =>
      transaction(() async {
        final plan = await _editableLoan(id);
        if (counterparty == null) return;
        final person = normalizeLoanPerson(counterparty);
        if (person.isEmpty || person.length > 80) {
          throw ArgumentError('Enter a valid name.');
        }
        final previous = normalizeLoanPerson(plan.counterparty ?? '');
        if (person == previous) return;

        final opening = LoanEntryKind.forPlan(plan.kind, repayment: false)!;
        final changesName = plan.name == opening.title(previous);
        await (update(paymentPlans)..where((p) => p.id.equals(id))).write(
          PaymentPlansCompanion(
            counterparty: Value(person),
            name: changesName
                ? Value(opening.title(person))
                : const Value.absent(),
          ),
        );
        if (previous.isEmpty) return;
        for (final repayment in [false, true]) {
          final entry = LoanEntryKind.forPlan(plan.kind, repayment: repayment)!;
          await (update(transactions)..where(
                (row) =>
                    row.planId.equals(id) &
                    (repayment
                        ? row.planPaymentId.isNotNull()
                        : row.planPaymentId.isNull()) &
                    row.note.equals(entry.title(previous)),
              ))
              .write(TransactionsCompanion(note: Value(entry.title(person))));
        }
      });

  Future<PaymentPlan> _editableLoan(int id) async {
    final row = await customSelect(
      "SELECT * FROM v_plan_progress WHERE id = ? AND kind IN ('debt', 'receivable') "
      'AND is_cancelled = 0 AND remaining_minor > 0',
      variables: [Variable.withInt(id)],
    ).getSingleOrNull();
    if (row == null) throw StateError('This loan is no longer outstanding.');
    return paymentPlans.map(row.data);
  }

  // ------------------------------------------------------------------- reads
  /// A loan can be borrowed or lent through several wallets.
  Stream<Map<int, Set<int>>> watchLoanWallets() {
    return customSelect(
      "SELECT DISTINCT t.plan_id, t.wallet_id FROM transactions t "
      "JOIN payment_plans p ON p.id = t.plan_id "
      "WHERE p.kind IN ('debt', 'receivable') AND p.is_cancelled = 0 AND t.plan_payment_id IS NULL",
      readsFrom: {transactions, paymentPlans},
    ).watch().map((rows) {
      final byPlan = <int, Set<int>>{};
      for (final row in rows) {
        (byPlan[row.read<int>('plan_id')] ??= {}).add(
          row.read<int>('wallet_id'),
        );
      }
      return byPlan;
    });
  }

  /// Plans with progress. [kind] null = all. Sorted by the next unpaid due date.
  Stream<List<PlanSummary>> watchPlans({PlanKind? kind, int? walletId}) {
    return customSelect(
      'SELECT pl.*, '
      '(SELECT MAX(s.last_paid_at) FROM v_plan_payment_status s '
      ' WHERE s.plan_id = pl.id) AS last_payment_at, '
      '(SELECT MIN(t.occurred_at) FROM transactions t '
      ' WHERE t.plan_id = pl.id AND t.plan_payment_id IS NULL) AS first_disbursement_at, '
      '(SELECT MAX(t.occurred_at) FROM transactions t '
      ' WHERE t.plan_id = pl.id AND t.plan_payment_id IS NULL) AS last_disbursement_at '
      'FROM v_plan_progress pl WHERE pl.is_cancelled = 0 '
      '${kind != null ? "AND pl.kind = ? " : ""}'
      '${walletId != null ? "AND pl.wallet_id = ? " : ""}'
      'ORDER BY next_due_date IS NULL, next_due_date',
      variables: [
        if (kind != null)
          Variable.withString(const PlanKindConverter().toSql(kind)),
        if (walletId != null) Variable.withInt(walletId),
      ],
      readsFrom: {paymentPlans, planPayments, transactions},
    ).watch().map(
      (rows) => rows
          .map(
            (r) => PlanSummary(
              plan: paymentPlans.map(r.data),
              totalMinor: r.read<int>('total_payable_minor'),
              paidMinor: r.read<int>('paid_minor'),
              nextDueDate: r.readNullable<String>('next_due_date'),
              lastPaymentAt: r.readNullable<String>('last_payment_at'),
              firstDisbursementAt: r.readNullable<String>(
                'first_disbursement_at',
              ),
              lastDisbursementAt: r.readNullable<String>(
                'last_disbursement_at',
              ),
              remainingMinor: r.read<int>('remaining_minor'),
            ),
          )
          .toList(),
    );
  }

  /// Posted installments already appear on the card ledger. Only future
  /// charges count toward the plan balance, including their fees and interest.
  Stream<List<CardInstallmentProgress>> watchActiveCardInstallments(
    int walletId,
    DateTime today,
  ) =>
      customSelect(
        '''
    WITH pending AS (
      SELECT * FROM ($pendingCardInstallments)
      WHERE wallet_id = ? AND start_date <= ?
    )
    SELECT pl.*, SUM(p.total_minor) AS remaining, COUNT(*) AS pending_count,
      (SELECT COUNT(*) FROM plan_payments s
       WHERE s.plan_id = pl.id AND s.skip_automatic_posting = 0) AS scheduled,
      (SELECT n.total_minor FROM pending n
       WHERE n.plan_id = pl.id ORDER BY n.seq LIMIT 1) AS next_amount
    FROM pending p JOIN payment_plans pl ON pl.id = p.plan_id
    GROUP BY pl.id ORDER BY MIN(p.due_date), pl.id
    ''',
        variables: [
          Variable.withInt(walletId),
          Variable.withString(toDbLocal(today).substring(0, 10)),
        ],
        readsFrom: {paymentPlans, planPayments, transactions},
      ).watch().map(
        (rows) => [
          for (final row in rows)
            (
              plan: paymentPlans.map(row.data),
              scheduled: row.read<int>('scheduled'),
              posted:
                  row.read<int>('scheduled') - row.read<int>('pending_count'),
              remainingMinor: row.read<int>('remaining'),
              nextMinor: row.read<int>('next_amount'),
            ),
        ],
      );

  /// The monthly rows of one plan with how much is paid on each.
  Stream<List<PlanPaymentStatus>> watchPayments(int planId) {
    return customSelect(
      'SELECT p.id, p.seq, p.due_date, p.total_minor, '
      'COALESCE(SUM(t.amount_minor),0) AS paid_minor '
      'FROM plan_payments p LEFT JOIN transactions t ON t.plan_payment_id = p.id '
      'WHERE p.plan_id = ? GROUP BY p.id ORDER BY p.seq',
      variables: [Variable.withInt(planId)],
      readsFrom: {planPayments, transactions},
    ).watch().map(
      (rows) => rows
          .map(
            (r) => PlanPaymentStatus(
              id: r.read<int>('id'),
              seq: r.read<int>('seq'),
              dueDate: r.read<String>('due_date'),
              totalMinor: r.read<int>('total_minor'),
              paidMinor: r.read<int>('paid_minor'),
            ),
          )
          .toList(),
    );
  }

  /// "How much is already locked in each coming month" (unpaid rows only).
  Stream<List<MonthLoad>> watchMonthlyLoad() {
    return customSelect(
      'SELECT month, currency, total_minor, payments FROM v_plan_monthly_load',
      readsFrom: {paymentPlans, planPayments, transactions},
    ).watch().map(
      (rows) => rows
          .map(
            (r) => MonthLoad(
              month: r.read<String>('month'),
              currency: r.read<String>('currency'),
              totalMinor: r.read<int>('total_minor'),
              payments: r.read<int>('payments'),
            ),
          )
          .toList(),
    );
  }

  Future<PaymentPlan> _plan(int id) =>
      (select(paymentPlans)..where((t) => t.id.equals(id))).getSingle();
}

// ------------------------------------------------------------ view models
typedef CardInstallmentProgress = ({
  PaymentPlan plan,
  int scheduled,
  int posted,
  int remainingMinor,
  int nextMinor,
});

class PlanSummary {
  PlanSummary({
    required this.plan,
    required this.totalMinor,
    required this.paidMinor,
    required this.nextDueDate,
    this.lastPaymentAt,
    this.firstDisbursementAt,
    this.lastDisbursementAt,
    int? remainingMinor,
  }) : remainingMinor = remainingMinor ?? totalMinor - paidMinor;
  final PaymentPlan plan;
  final int totalMinor;
  final int paidMinor;
  final String? nextDueDate; // null = fully paid
  final String? lastPaymentAt;
  final String? firstDisbursementAt;
  final String? lastDisbursementAt;
  final int remainingMinor;
  bool get isFinished => nextDueDate == null;
}

class PlanPaymentStatus {
  PlanPaymentStatus({
    required this.id,
    required this.seq,
    required this.dueDate,
    required this.totalMinor,
    required this.paidMinor,
  });
  final int id;
  final int seq;
  final String dueDate;
  final int totalMinor;
  final int paidMinor;
  bool get isPaid => paidMinor >= totalMinor;
}

class MonthLoad {
  MonthLoad({
    required this.month,
    required this.currency,
    required this.totalMinor,
    required this.payments,
  });
  final String month; // 'YYYY-MM'
  final String currency;
  final int totalMinor;
  final int payments;
}

// ------------------------------------------------- TransactionsDao changes
// addEntry(): replace the loanId / loanInstallmentId parameters with
//   int? planId, int? planPaymentId
// pass them to TransactionsCompanion.insert (planId: Value(planId), planPaymentId: Value(planPaymentId))
// and delete both loansDao.refreshStatus(...) calls (also in updateEntry / deleteEntry),
// because status is derived now, nothing to refresh.
// Optional filter for "history of this plan" in watchTransactions():
//   if (planId != null) conds.add(transactions.planId.equals(planId));
