import 'dart:convert';

import 'package:drift/drift.dart';

import '../app_database.dart';
import '../wallet_funds.dart';
import '../tables.dart';

part 'transactions_dao.g.dart';

typedef _OpenLoan = ({ReceivableRow balance, int? paymentId});

@DriftAccessor(
  tables: [
    Transactions,
    TransactionPhotos,
    Wallets,
    Categories,
    PaymentPlans,
    PlanPayments,
    RecurringRules,
    RecurringRuleDates,
    TxBookmarks,
  ],
)
class TransactionsDao extends DatabaseAccessor<AppDatabase>
    with _$TransactionsDaoMixin {
  TransactionsDao(super.attachedDatabase);

  Stream<List<Uint8List>> watchPhotos(int transactionId) =>
      (select(transactionPhotos)
            ..where((p) => p.transactionId.equals(transactionId))
            ..orderBy([(p) => OrderingTerm.asc(p.position)]))
          .watch()
          .map((rows) => [for (final row in rows) row.jpeg]);

  Stream<Uint8List?> watchPhoto(int transactionId) =>
      watchPhotos(transactionId).map((photos) => photos.firstOrNull);

  Future<void> setPhoto(int transactionId, Uint8List? jpeg) =>
      setPhotos(transactionId, [?jpeg]);

  Future<void> setPhotos(int transactionId, List<Uint8List> photos) =>
      transaction(() async {
        await (delete(
          transactionPhotos,
        )..where((p) => p.transactionId.equals(transactionId))).go();
        if (photos.isEmpty) return;
        await batch(
          (batch) => batch.insertAll(transactionPhotos, [
            for (final (position, jpeg) in photos.indexed)
              TransactionPhoto(
                transactionId: transactionId,
                position: position,
                jpeg: jpeg,
              ),
          ]),
        );
      });

  // ------------------------------------------------------------------ writes
  /// Only a loan entry can omit the wallet.
  Future<int> addEntry({
    required TxType type,
    required int? walletId,
    required int amountMinor,
    required DateTime occurredAt,
    int? categoryId,
    String? note,
    String? description,
    int? planId,
    int? planPaymentId,
    int? recurringRuleId,
  }) {
    if (type == TxType.transfer) {
      throw ArgumentError('use addTransfer for transfers');
    }
    return into(transactions).insert(
      TransactionsCompanion.insert(
        type: type,
        walletId: Value(walletId),
        amountMinor: amountMinor,
        occurredAt: toDbLocal(occurredAt),
        categoryId: Value(categoryId),
        note: Value(note),
        description: Value(description),
        planId: Value(planId),
        planPaymentId: Value(planPaymentId),
        recurringRuleId: Value(recurringRuleId),
      ),
    );
  }

  /// One row. For different currencies pass [toAmountMinor] (the amount received).
  /// Paying a credit-card bill = transfer from a bank wallet to the card wallet.
  Future<int> addTransfer({
    required int fromWalletId,
    required int toWalletId,
    required int amountMinor,
    required DateTime occurredAt,
    int feeMinor = 0,
    int? toAmountMinor,
    String? note,
    String? description,
    int? recurringRuleId,
  }) => into(transactions).insert(
    TransactionsCompanion.insert(
      type: TxType.transfer,
      walletId: Value(fromWalletId),
      toWalletId: Value(toWalletId),
      amountMinor: amountMinor,
      feeMinor: Value(feeMinor),
      toAmountMinor: Value(toAmountMinor),
      occurredAt: toDbLocal(occurredAt),
      note: Value(note),
      description: Value(description),
      recurringRuleId: Value(recurringRuleId),
    ),
  );

  Future<void> updateEntry(
    int id,
    TransactionsCompanion changes,
  ) => transaction(() async {
    final linked = await (select(
      attachedDatabase.assetPurchases,
    )..where((row) => row.transactionId.equals(id))).getSingleOrNull();
    if (linked != null) {
      throw StateError('Edit this expense through its asset purchase.');
    }
    final entry = await getEntry(id);
    if (entry == null) return;
    if (changes.amountMinor.present) {
      await _adjustLoanForEntry(
        entry,
        changes.amountMinor.value - entry.amountMinor,
      );
    }
    await (update(transactions)..where((t) => t.id.equals(id))).write(changes);
    if (changes.walletId.present && changes.walletId.value != entry.walletId) {
      await _syncOpeningWallet(entry);
    }
  });

  Future<int> duplicateEntry(int id) => transaction(() async {
    final entry = await getEntry(id);
    if (entry == null) throw StateError('Transaction no longer exists.');
    await _adjustLoanForEntry(entry, entry.amountMinor);
    return into(transactions).insert(
      entry
          .toCompanion(false)
          .copyWith(
            id: const Value.absent(),
            uuid: const Value.absent(),
            createdAt: const Value.absent(),
            updatedAt: const Value.absent(),
          ),
    );
  });

  Future<void> deleteEntry(int id) => transaction(() async {
    final entry = await getEntry(id);
    if (entry == null) return;
    await _adjustLoanForEntry(entry, -entry.amountMinor);
    if (entry.planPaymentId case final paymentId?) {
      final plan = await (select(
        paymentPlans,
      )..where((p) => p.id.equals(entry.planId!))).getSingleOrNull();
      if (plan?.kind == PlanKind.cardInstallment) {
        await attachedDatabase.plansDao.skipAutomaticPayment(paymentId);
      }
    }
    await (delete(transactions)..where((t) => t.id.equals(id))).go();
    await _syncOpeningWallet(entry);
  });

  // The first opening supplies the plan's optional default wallet.
  Future<void> _syncOpeningWallet(TransactionEntry entry) async {
    final planId = entry.planId;
    if (planId == null || entry.planPaymentId != null) return;
    await customUpdate(
      'UPDATE payment_plans SET wallet_id = (SELECT wallet_id FROM transactions '
      'WHERE plan_id = ? AND plan_payment_id IS NULL ORDER BY id LIMIT 1) '
      "WHERE id = ? AND kind IN ('debt', 'receivable')",
      variables: [Variable.withInt(planId), Variable.withInt(planId)],
      updates: {paymentPlans},
    );
  }

  // ------------------------------------------------------------------- reads
  Future<TransactionEntry?> getEntry(int id) =>
      (select(transactions)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<DateTime>> watchTransactionMonths() {
    final month = transactions.occurredAt.substr(1, 7);
    return (selectOnly(transactions, distinct: true)
          ..addColumns([month])
          ..where(transactions.walletId.isNotNull()))
        .map((row) => DateTime.parse('${row.read(month)!}-01'))
        .watch();
  }

  /// Main list. [toExclusive] is an exclusive upper bound (e.g. first day of next month).
  /// [walletId] matches both the source and the destination of transfers.
  Stream<List<TransactionListItem>> watchTransactions({
    DateTime? from,
    DateTime? toExclusive,
    int? walletId,
    int? categoryId,
    TxType? type,
    int? limit,
    int? planId,
    Set<int> walletIds = const {},
    Set<int> categoryIds = const {},
    Set<TxType> types = const {},
    bool includeLoans = false,
    Set<DateTime> months = const {},
  }) {
    final conditions = _historyConditions(
      from: from,
      toExclusive: toExclusive,
      walletId: walletId,
      walletIds: walletIds,
      categoryIds: categoryIds,
      types: types,
      includeLoans: includeLoans,
      months: months,
    );
    if (categoryId != null) {
      conditions.add(transactions.categoryId.equals(categoryId));
    }
    if (type != null) conditions.add(transactions.type.equalsValue(type));
    if (planId != null) conditions.add(transactions.planId.equals(planId));
    // A small preview fits in a single join. For full histories, read each
    // wallet, category, and icon (including custom image bytes) only once.
    if (limit != null) {
      return _transactionItems(conditions, limit: limit).watch();
    }
    // Drift keys live queries by SQL and arguments. Keep this signal distinct
    // from watchRates(), which tracks a different set of tables.
    return customSelect(
      'SELECT 1 AS history_changed',
      readsFrom: {
        transactions,
        wallets,
        categories,
        appIcons,
        paymentPlans,
        attachedDatabase.assetPurchases,
      },
    ).watch().asyncMap(
      (_) => transaction(() => _historySnapshot(conditions, includeLoans)),
    );
  }

  Future<List<TransactionListItem>> _historySnapshot(
    List<Expression<bool>> conditions,
    bool includeLoans,
  ) async {
    final purchases = attachedDatabase.assetPurchases;
    final query = select(transactions).join([
      leftOuterJoin(
        purchases,
        purchases.transactionId.equalsExp(transactions.id),
      ),
      if (includeLoans)
        leftOuterJoin(
          paymentPlans,
          paymentPlans.id.equalsExp(transactions.planId),
          useColumns: false,
        ),
    ]);
    if (conditions.isNotEmpty) query.where(conditions.reduce((a, b) => a & b));
    query.orderBy(_historyOrder);
    final rows = await query
        .map(
          (r) => (
            tx: r.readTable(transactions),
            purchase: r.readTableOrNull(purchases),
          ),
        )
        .get();
    if (rows.isEmpty) return const [];

    final walletIds = <int>{};
    final categoryIds = <int>{};
    final planIds = <int>{};
    for (final (:tx, purchase: _) in rows) {
      if (tx.walletId case final id?) walletIds.add(id);
      if (tx.toWalletId case final id?) walletIds.add(id);
      if (tx.categoryId case final id?) categoryIds.add(id);
      if (tx.planId case final id?) planIds.add(id);
    }
    final walletById = await _byId(walletIds, wallets, wallets.id, (w) => w.id);
    final categoryById = await _byId(
      categoryIds,
      categories,
      categories.id,
      (c) => c.id,
    );
    final planById = await _byId(
      planIds,
      paymentPlans,
      paymentPlans.id,
      (p) => p.id,
    );
    final iconById = await _byId(
      {for (final category in categoryById.values) ?category.iconId},
      appIcons,
      appIcons.id,
      (icon) => icon.id,
    );
    return [
      for (final (:tx, :purchase) in rows)
        if (walletById[tx.walletId] case final wallet?)
          TransactionListItem(
            tx: tx,
            wallet: wallet,
            category: categoryById[tx.categoryId],
            categoryIcon: iconById[categoryById[tx.categoryId]?.iconId],
            toWallet: walletById[tx.toWalletId],
            plan: planById[tx.planId],
            assetPurchase: purchase,
          ),
    ];
  }

  Future<Map<int, D>> _byId<T extends Table, D>(
    Set<int> ids,
    TableInfo<T, D> table,
    Expression<int> column,
    int Function(D) id,
  ) async {
    final result = <int, D>{};
    // Keep bound parameters below the limit on older SQLite versions.
    final keys = ids.toList();
    for (var i = 0; i < keys.length; i += 500) {
      final rows = await (select(
        table,
      )..where((_) => column.isIn(keys.skip(i).take(500)))).get();
      for (final row in rows) {
        result[id(row)] = row;
      }
    }
    return result;
  }

  List<OrderingTerm> get _historyOrder => [
    OrderingTerm.desc(transactions.occurredAt),
    OrderingTerm.desc(transactions.id),
  ];

  Future<List<TransactionListItem>> exportTransactions({
    required DateTime from,
    required DateTime toExclusive,
    required Set<int> walletIds,
  }) => _transactionItems(
    _historyConditions(
      from: from,
      toExclusive: toExclusive,
      walletIds: walletIds,
      types: const {},
      includeLoans: false,
      months: const {},
    ),
    withIcons: false,
  ).get();

  // A plan's own history includes entries that never posted to a wallet.
  Selectable<TransactionDetails<Wallet?>> planEntries(
    int planId, {
    bool openingsOnly = false,
  }) {
    final icons = attachedDatabase.appIcons;
    final query =
        select(transactions).join([
            innerJoin(
              paymentPlans,
              paymentPlans.id.equalsExp(transactions.planId),
            ),
            leftOuterJoin(wallets, wallets.id.equalsExp(transactions.walletId)),
            leftOuterJoin(
              categories,
              categories.id.equalsExp(transactions.categoryId),
            ),
            leftOuterJoin(icons, icons.id.equalsExp(categories.iconId)),
          ])
          ..where(transactions.planId.equals(planId))
          ..orderBy(_historyOrder);
    if (openingsOnly) query.where(transactions.planPaymentId.isNull());
    return query.map(
      (row) => TransactionDetails<Wallet?>(
        tx: row.readTable(transactions),
        wallet: row.readTableOrNull(wallets),
        plan: row.readTable(paymentPlans),
        category: row.readTableOrNull(categories),
        categoryIcon: row.readTableOrNull(icons),
      ),
    );
  }

  Future<List<TransactionDetails<Wallet?>>> getLoanDisbursements(int planId) =>
      planEntries(planId, openingsOnly: true).get();

  Selectable<TransactionListItem> _transactionItems(
    List<Expression<bool>> conds, {
    int? limit,
    bool withIcons = true,
  }) {
    final toWallet = attachedDatabase.alias(wallets, 'to_wallet');
    final categoryIcon = attachedDatabase.appIcons;
    final purchases = attachedDatabase.assetPurchases;
    final q = select(transactions).join([
      innerJoin(wallets, wallets.id.equalsExp(transactions.walletId)),
      leftOuterJoin(
        purchases,
        purchases.transactionId.equalsExp(transactions.id),
      ),
      leftOuterJoin(
        categories,
        categories.id.equalsExp(transactions.categoryId),
      ),
      leftOuterJoin(toWallet, toWallet.id.equalsExp(transactions.toWalletId)),
      if (withIcons)
        leftOuterJoin(
          categoryIcon,
          categoryIcon.id.equalsExp(categories.iconId),
        ),
      leftOuterJoin(
        paymentPlans,
        paymentPlans.id.equalsExp(transactions.planId),
      ),
    ]);

    if (conds.isNotEmpty) q.where(conds.reduce((a, b) => a & b));
    q.orderBy(_historyOrder);
    if (limit != null) q.limit(limit);

    return q.map(
      (r) => TransactionListItem(
        tx: r.readTable(transactions),
        wallet: r.readTable(wallets),
        category: r.readTableOrNull(categories),
        categoryIcon: withIcons ? r.readTableOrNull(categoryIcon) : null,
        toWallet: r.readTableOrNull(toWallet),
        plan: r.readTableOrNull(paymentPlans),
        assetPurchase: r.readTableOrNull(purchases),
      ),
    );
  }

  /// The filter preview needs only a count, even for a large history.
  Stream<int> watchHistoryCount({
    DateTime? from,
    DateTime? toExclusive,
    int? walletId,
    required Set<int> walletIds,
    Set<int> categoryIds = const {},
    required Set<TxType> types,
    required bool includeLoans,
    required Set<DateTime> months,
  }) {
    final count = transactions.id.count();
    final query = selectOnly(transactions)..addColumns([count]);
    if (includeLoans) {
      query.join([
        leftOuterJoin(
          paymentPlans,
          paymentPlans.id.equalsExp(transactions.planId),
          useColumns: false,
        ),
      ]);
    }
    final conds = _historyConditions(
      from: from,
      toExclusive: toExclusive,
      walletId: walletId,
      walletIds: walletIds,
      categoryIds: categoryIds,
      types: types,
      includeLoans: includeLoans,
      months: months,
    );
    if (conds.isNotEmpty) query.where(conds.reduce((a, b) => a & b));
    return query.map((row) => row.read(count)!).watchSingle();
  }

  List<Expression<bool>> _historyConditions({
    DateTime? from,
    DateTime? toExclusive,
    int? walletId,
    required Set<int> walletIds,
    Set<int> categoryIds = const {},
    required Set<TxType> types,
    required bool includeLoans,
    required Set<DateTime> months,
  }) {
    // Unlinked loans affect outstanding balances, not wallet history or reports.
    final conds = <Expression<bool>>[transactions.walletId.isNotNull()];
    if (categoryIds.isNotEmpty) {
      conds.add(transactions.categoryId.isIn(categoryIds));
    }
    if (from != null) {
      conds.add(transactions.occurredAt.isBiggerOrEqualValue(toDbLocal(from)));
    }
    if (toExclusive != null) {
      conds.add(
        transactions.occurredAt.isSmallerThanValue(toDbLocal(toExclusive)),
      );
    }
    if (walletId != null) {
      conds.add(
        transactions.walletId.equals(walletId) |
            transactions.toWalletId.equals(walletId),
      );
    }
    // Match either side of a transfer in one query so it appears only once.
    if (walletIds.isNotEmpty) {
      conds.add(
        transactions.walletId.isIn(walletIds) |
            transactions.toWalletId.isIn(walletIds),
      );
    }
    // Loan entries are also income or expenses. Match either choice once.
    if (includeLoans) {
      final loan = paymentPlans.kind.isInValues(const [
        PlanKind.debt,
        PlanKind.receivable,
      ]);
      conds.add(
        types.isEmpty ? loan : loan | transactions.type.isInValues(types),
      );
    } else if (types.isNotEmpty) {
      conds.add(transactions.type.isInValues(types));
    }
    if (months.isNotEmpty) {
      conds.add(
        transactions.occurredAt
            .substr(1, 7)
            .isIn(months.map((date) => toDbLocal(date).substring(0, 7))),
      );
    }
    return conds;
  }

  /// Spending (or income) per category in a period, per currency. Pie-chart data.
  Stream<List<CategoryTotal>> watchTotalsByCategory({
    required TxType type,
    required DateTime from,
    required DateTime toExclusive,
    Set<int> walletIds = const {},
    Set<int> categoryIds = const {},
  }) {
    return customSelect(
      'SELECT c.id AS category_id, c.name AS category_name, '
      'c.sort_order AS category_sort_order, w.currency AS currency, '
      'SUM(t.amount_minor) AS total_minor '
      'FROM transactions t '
      'JOIN wallets w ON w.id = t.wallet_id '
      'LEFT JOIN categories c ON c.id = t.category_id '
      'WHERE t.type = ? AND t.occurred_at >= ? AND t.occurred_at < ? '
      '${walletIds.isEmpty ? '' : _walletScope} '
      '${categoryIds.isEmpty ? '' : _categoryScope} '
      'GROUP BY c.id, w.currency ORDER BY total_minor DESC',
      variables: [
        Variable.withString(const TxTypeConverter().toSql(type)),
        Variable.withString(toDbLocal(from)),
        Variable.withString(toDbLocal(toExclusive)),
        if (walletIds.isNotEmpty)
          Variable.withString(jsonEncode(walletIds.toList())),
        if (categoryIds.isNotEmpty)
          Variable.withString(jsonEncode(categoryIds.toList())),
      ],
      readsFrom: {transactions, categories, wallets},
    ).watch().map(
      (rows) => rows
          .map(
            (r) => CategoryTotal(
              categoryId: r.readNullable<int>('category_id'),
              categoryName: r.readNullable<String>('category_name'),
              categorySortOrder: r.readNullable<int>('category_sort_order'),
              currency: r.read<String>('currency'),
              totalMinor: r.read<int>('total_minor'),
            ),
          )
          .toList(),
    );
  }

  static const _walletScope =
      'AND t.wallet_id IN (SELECT value FROM json_each(?))';
  static const _categoryScope =
      'AND t.category_id IN (SELECT value FROM json_each(?))';

  /// One live query for the chart. Each range has an exclusive end. Keep
  /// empty buckets and the caller's order, even for uneven calendar ranges.
  Stream<List<List<PeriodSummary>>> watchSummaries(
    List<({DateTime start, DateTime end})> ranges, {
    Set<int> walletIds = const {},
    Set<int> categoryIds = const {},
  }) {
    final count = ranges.length;
    if (count == 0) return Stream.value(const []);
    final values = List.generate(count, (i) => '($i, ?, ?)').join(',');
    return customSelect(
      'WITH periods(bucket, start_at, end_at) AS (VALUES $values) '
      'SELECT p.bucket, w.currency AS currency, '
      "COALESCE(SUM(CASE WHEN t.type = 'income'  THEN t.amount_minor END), 0) AS income_minor, "
      "COALESCE(SUM(CASE WHEN t.type = 'expense' THEN t.amount_minor END), 0) AS expense_minor "
      'FROM periods p JOIN transactions t ON t.occurred_at >= p.start_at AND t.occurred_at < p.end_at '
      'JOIN wallets w ON w.id = t.wallet_id '
      "WHERE t.type IN ('income','expense') "
      '${walletIds.isEmpty ? '' : _walletScope} '
      '${categoryIds.isEmpty ? '' : _categoryScope} '
      'GROUP BY p.bucket, w.currency ORDER BY p.bucket, w.currency',
      variables: [
        for (final range in ranges) ...[
          Variable.withString(toDbLocal(range.start)),
          Variable.withString(toDbLocal(range.end)),
        ],
        if (walletIds.isNotEmpty)
          Variable.withString(jsonEncode(walletIds.toList())),
        if (categoryIds.isNotEmpty)
          Variable.withString(jsonEncode(categoryIds.toList())),
      ],
      readsFrom: {transactions, wallets},
    ).watch().map((rows) {
      final result = List.generate(count, (_) => <PeriodSummary>[]);
      for (final row in rows) {
        result[row.read<int>('bucket')].add(
          PeriodSummary(
            currency: row.read<String>('currency'),
            incomeMinor: row.read<int>('income_minor'),
            expenseMinor: row.read<int>('expense_minor'),
          ),
        );
      }
      return result;
    });
  }

  Future<int> planOutstanding(int planId) async {
    final r = await customSelect(
      'SELECT CASE WHEN p.is_cancelled = 1 THEN 0 ELSE p.principal_minor - COALESCE((SELECT SUM(t.amount_minor) '
      'FROM transactions t WHERE t.plan_id = p.id AND t.plan_payment_id IS NOT NULL), 0) END AS left_minor '
      'FROM payment_plans p WHERE p.id = ?',
      variables: [Variable.withInt(planId)],
      readsFrom: {paymentPlans, transactions},
    ).getSingle();
    return r.read<int>('left_minor');
  }

  Future<int> lendMoney({
    required String counterparty,
    int? walletId,
    required String currency,
    required int amountMinor,
    required DateTime occurredAt,
    String? note,
    String? description,
    List<Uint8List> photos = const [],
  }) => _recordLoanDisbursement(
    photos: photos,
    kind: PlanKind.receivable,
    counterparty: counterparty,
    walletId: walletId,
    currency: currency,
    amountMinor: amountMinor,
    occurredAt: occurredAt,
    note: note,
    description: description,
  );

  /// Someone pays you back (partial or full).
  Future<int> receiveRepayment({
    required int planId,
    int? walletId,
    required int amountMinor,
    required DateTime occurredAt,
    String? note,
    String? description,
  }) => _recordLoanRepayment(
    kind: PlanKind.receivable,
    planId: planId,
    walletId: walletId,
    amountMinor: amountMinor,
    occurredAt: occurredAt,
    note: note,
    description: description,
  );

  Stream<List<String>> watchLoanPeople() {
    final query = select(paymentPlans)
      ..where(
        (p) =>
            p.kind.equalsValue(PlanKind.debt) |
            p.kind.equalsValue(PlanKind.receivable),
      )
      ..orderBy([(p) => OrderingTerm.asc(p.id)]);
    return query.watch().map((plans) {
      final names = <String, String>{};
      for (final plan in plans) {
        final person = normalizeLoanPerson(plan.counterparty ?? '');
        if (person.isNotEmpty) {
          names.putIfAbsent(loanPersonKey(person), () => person);
        }
      }
      return (names.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
          .map((entry) => entry.value)
          .toList();
    });
  }

  Selectable<_OpenLoan> _openLoans(PlanKind kind) =>
      customSelect(
        '''
    SELECT p.id, p.counterparty, p.currency, p.principal_minor, c.symbol, c.minor_unit,
           p.principal_minor - COALESCE(SUM(CASE WHEN t.plan_payment_id IS NOT NULL THEN t.amount_minor END), 0) AS left_minor,
           (SELECT CASE WHEN COUNT(*) = 1 THEN MAX(CASE WHEN s.seq = 1
                       AND s.principal_minor = p.principal_minor
                       AND s.total_minor = p.principal_minor THEN s.id END) END
            FROM plan_payments s WHERE s.plan_id = p.id AND p.term_months = 1
              AND p.interest_rate_bp = 0 AND p.admin_fee_minor = 0) AS running_payment_id
    FROM payment_plans p JOIN currencies c ON c.code = p.currency
    LEFT JOIN transactions t ON t.plan_id = p.id
    WHERE p.kind = ? AND p.is_cancelled = 0
    GROUP BY p.id HAVING left_minor > 0 ORDER BY p.start_date DESC, p.id DESC
    ''',
        variables: [Variable.withString(kind.sql)],
        readsFrom: {
          paymentPlans,
          planPayments,
          transactions,
          attachedDatabase.currencies,
        },
      ).map(
        (r) => (
          balance: ReceivableRow(
            planId: r.read<int>('id'),
            counterparty: normalizeLoanPerson(
              r.readNullable<String>('counterparty') ?? '',
            ),
            currency: r.read<String>('currency'),
            symbol: r.read<String>('symbol'),
            minorUnit: r.read<int>('minor_unit'),
            principalMinor: r.read<int>('principal_minor'),
            leftMinor: r.read<int>('left_minor'),
          ),
          paymentId: r.readNullable<int>('running_payment_id'),
        ),
      );

  Stream<List<ReceivableRow>> watchOpenPlans(PlanKind kind) =>
      _openLoans(kind).watch().map((loans) {
        final groups = <(String, String, int?), ReceivableRow>{};
        for (final loan in loans) {
          final balance = loan.balance;
          final name = loanPersonKey(balance.counterparty);
          final key = (
            name,
            balance.currency,
            name.isEmpty || loan.paymentId == null ? balance.planId : null,
          );
          final existing = groups[key];
          final useEarlierName =
              existing != null && balance.planId < existing.planId;
          groups[key] = existing == null
              ? balance
              : ReceivableRow(
                  planId: useEarlierName ? balance.planId : existing.planId,
                  counterparty: useEarlierName
                      ? balance.counterparty
                      : existing.counterparty,
                  currency: existing.currency,
                  symbol: existing.symbol,
                  minorUnit: existing.minorUnit,
                  principalMinor:
                      existing.principalMinor + balance.principalMinor,
                  leftMinor: existing.leftMinor + balance.leftMinor,
                );
        }
        return groups.values.toList();
      });

  bool _matchesLoanPerson(_OpenLoan loan, String person, String currency) =>
      loan.paymentId != null &&
      loan.balance.currency == currency &&
      loanPersonKey(loan.balance.counterparty) == loanPersonKey(person);

  Future<int> borrowMoney({
    required String counterparty,
    int? walletId,
    required String currency,
    required int amountMinor,
    required DateTime occurredAt,
    String? note,
    String? description,
    List<Uint8List> photos = const [],
  }) => _recordLoanDisbursement(
    photos: photos,
    kind: PlanKind.debt,
    counterparty: counterparty,
    walletId: walletId,
    currency: currency,
    amountMinor: amountMinor,
    occurredAt: occurredAt,
    note: note,
    description: description,
  );

  Future<int> _recordLoanDisbursement({
    required List<Uint8List> photos,
    required PlanKind kind,
    required String counterparty,
    int? walletId,
    required String currency,
    required int amountMinor,
    required DateTime occurredAt,
    required String? note,
    required String? description,
  }) => transaction(() async {
    final person = normalizeLoanPerson(counterparty);
    if (person.isEmpty || amountMinor <= 0) {
      throw ArgumentError('Enter a person and a positive amount');
    }
    final entry = LoanEntryKind.forPlan(kind, repayment: false)!;
    final loans = await _openLoans(kind).get();
    final matching =
        loans
            .where((loan) => _matchesLoanPerson(loan, person, currency))
            .toList()
          ..sort((a, b) => a.balance.planId.compareTo(b.balance.planId));
    final existing = matching.firstOrNull;
    late final int planId;
    if (existing == null) {
      final date = toDbLocal(occurredAt).substring(0, 10);
      final name = entry.title(person);
      planId = await into(paymentPlans).insert(
        PaymentPlansCompanion.insert(
          name: name.length > 120 ? name.substring(0, 120) : name,
          kind: kind,
          currency: currency,
          principalMinor: amountMinor,
          termMonths: 1,
          startDate: date,
          counterparty: Value(person),
          walletId: Value(walletId),
          note: Value(note),
        ),
      );
      await into(planPayments).insert(
        PlanPaymentsCompanion.insert(
          planId: planId,
          seq: 1,
          dueDate: date,
          principalMinor: amountMinor,
          totalMinor: amountMinor,
        ),
      );
    } else {
      planId = existing.balance.planId;
      final principal = await _combineLoanBalances(existing, matching);
      await _setLoanPrincipal(
        planId,
        existing.paymentId!,
        principal + amountMinor,
      );
    }
    final transactionId = await addEntry(
      type: kind == PlanKind.debt ? TxType.income : TxType.expense,
      walletId: walletId,
      amountMinor: amountMinor,
      occurredAt: occurredAt,
      categoryId: await attachedDatabase.categoriesDao.loanCategoryId(entry),
      note: note ?? entry.title(existing?.balance.counterparty ?? person),
      description: description,
      planId: planId,
    );
    if (photos.isNotEmpty) await setPhotos(transactionId, photos);
    return planId;
  });

  /// Older single-payment loans become one balance when that person is used again.
  Future<int> _combineLoanBalances(
    _OpenLoan target,
    List<_OpenLoan> loans,
  ) async {
    var principal = target.balance.principalMinor;
    for (final loan in loans) {
      final sourceId = loan.balance.planId;
      if (sourceId == target.balance.planId) continue;
      for (final repayment in [false, true]) {
        await (update(transactions)..where(
              (t) =>
                  t.planId.equals(sourceId) &
                  (repayment
                      ? t.planPaymentId.isNotNull()
                      : t.planPaymentId.isNull()),
            ))
            .write(
              TransactionsCompanion(
                planId: Value(target.balance.planId),
                planPaymentId: Value(repayment ? target.paymentId : null),
              ),
            );
      }
      await (update(paymentPlans)..where((p) => p.id.equals(sourceId))).write(
        const PaymentPlansCompanion(isCancelled: Value(true)),
      );
      principal += loan.balance.principalMinor;
    }
    return principal;
  }

  Future<void> _setLoanPrincipal(int planId, int paymentId, int amount) async {
    await (update(paymentPlans)..where((p) => p.id.equals(planId))).write(
      PaymentPlansCompanion(principalMinor: Value(amount)),
    );
    await (update(planPayments)..where((p) => p.id.equals(paymentId))).write(
      PlanPaymentsCompanion(
        principalMinor: Value(amount),
        totalMinor: Value(amount),
      ),
    );
  }

  Future<void> _adjustLoanForEntry(TransactionEntry entry, int change) async {
    final planId = entry.planId;
    if (planId == null || change == 0) return;
    final plan = await (select(
      paymentPlans,
    )..where((p) => p.id.equals(planId))).getSingle();
    if (plan.kind == PlanKind.cardInstallment ||
        plan.isCancelled ||
        plan.termMonths != 1 ||
        plan.interestRateBp != 0 ||
        plan.adminFeeMinor != 0) {
      return;
    }
    final schedule = await (select(
      planPayments,
    )..where((p) => p.planId.equals(planId))).get();
    if (schedule.length != 1 ||
        schedule.single.seq != 1 ||
        schedule.single.principalMinor != plan.principalMinor ||
        schedule.single.totalMinor != plan.principalMinor) {
      return;
    }

    final outstanding = await planOutstanding(planId);
    if (entry.planPaymentId != null) {
      if (change > 0 && change > outstanding) {
        throw ArgumentError('Payment is more than the outstanding amount');
      }
      return;
    }
    if (change < 0 && -change > outstanding) {
      throw ArgumentError(
        'The loan amount cannot be lower than its repayments',
      );
    }
    final amount = plan.principalMinor + change;
    if (amount == 0) {
      await (update(paymentPlans)..where((p) => p.id.equals(planId))).write(
        const PaymentPlansCompanion(isCancelled: Value(true)),
      );
    } else {
      await _setLoanPrincipal(planId, schedule.single.id, amount);
    }
  }

  /// You pay your debt back (partial or full).
  Future<int> payDebt({
    required int planId,
    int? walletId,
    required int amountMinor,
    required DateTime occurredAt,
    String? note,
    String? description,
  }) => _recordLoanRepayment(
    kind: PlanKind.debt,
    planId: planId,
    walletId: walletId,
    amountMinor: amountMinor,
    occurredAt: occurredAt,
    note: note,
    description: description,
  );

  Future<int> _recordLoanRepayment({
    required PlanKind kind,
    required int planId,
    int? walletId,
    required int amountMinor,
    required DateTime occurredAt,
    required String? note,
    required String? description,
  }) => transaction(() async {
    final plan = await (select(
      paymentPlans,
    )..where((p) => p.id.equals(planId))).getSingleOrNull();
    if (plan == null || plan.kind != kind || plan.isCancelled) {
      throw StateError('Select an open ${kind.sql} to record this payment');
    }
    final open = await _openLoans(kind).get();
    final anchor = open
        .where((loan) => loan.balance.planId == planId)
        .firstOrNull;
    final person = plan.counterparty?.trim() ?? '';
    final matching = anchor?.paymentId == null || person.isEmpty
        ? <_OpenLoan>[]
        : open
              .where((loan) => _matchesLoanPerson(loan, person, plan.currency))
              .toList();
    final left = matching.isEmpty
        ? await planOutstanding(planId)
        : matching.fold(0, (total, loan) => total + loan.balance.leftMinor);
    if (amountMinor <= 0 || amountMinor > left) {
      throw ArgumentError('Payment is more than the outstanding amount');
    }
    if (matching.length > 1) {
      final principal = await _combineLoanBalances(anchor!, matching);
      await _setLoanPrincipal(planId, anchor.paymentId!, principal);
    }
    final pay = await (select(
      planPayments,
    )..where((t) => t.planId.equals(planId) & t.seq.equals(1))).getSingle();
    final entry = LoanEntryKind.forPlan(kind, repayment: true)!;
    return addEntry(
      type: kind == PlanKind.debt ? TxType.expense : TxType.income,
      walletId: walletId,
      amountMinor: amountMinor,
      occurredAt: occurredAt,
      categoryId: await attachedDatabase.categoriesDao.loanCategoryId(entry),
      note: note ?? (person.isEmpty ? entry.categoryName : entry.title(person)),
      description: description,
      planId: planId,
      planPaymentId: pay.id,
    );
  });

  // ═════════════════════════════ recurring ═════════════════════════════

  static String _p2(int v) => v.toString().padLeft(2, '0');
  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_p2(d.month)}-${_p2(d.day)}';
  static DateTime _at(String ymd, String hhmm) =>
      DateTime.parse('${ymd}T$hhmm:00');

  // Day 31 becomes the last day of shorter months, but the anchor stays 31.
  static DateTime _clampMonth(int y, int m, int day) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day);
  }

  static DateTime nextDate(DateTime from, String freq, int n, int anchorDay) {
    switch (freq) {
      case RecurFreq.daily:
        return DateTime(from.year, from.month, from.day + n);
      case RecurFreq.weekly:
        return DateTime(from.year, from.month, from.day + 7 * n);
      case RecurFreq.yearly:
        return _clampMonth(from.year + n, from.month, anchorDay);
      default: // monthly
        final m = from.month - 1 + n;
        return _clampMonth(from.year + m ~/ 12, m % 12 + 1, anchorDay);
    }
  }

  /// Creates a rule.
  /// - Repeating: [startDate] is the first occurrence (date + time). Set
  ///   [firstAlreadyPosted] when the user just saved that transaction, so the rule starts
  ///   at the NEXT occurrence and does not duplicate it.
  /// - Custom ([frequency] = RecurFreq.custom): pass [customDates]; every date is posted at
  ///   [timeOfDay] (default 09:00).
  Future<int> createRule({
    required TxType type,
    required int walletId,
    int? toWalletId,
    int? categoryId,
    required int amountMinor,
    int feeMinor = 0,
    int? toAmountMinor,
    String? note,
    String? description,
    required String frequency,
    int intervalCount = 1,
    required DateTime startDate,
    DateTime? endDate,
    String? timeOfDay,
    List<DateTime> customDates = const [],
    bool firstAlreadyPosted = false,
  }) => transaction(() async {
    final isCustom = frequency == RecurFreq.custom;
    if (amountMinor <= 0) throw ArgumentError('amount must be greater than 0');
    if (type == TxType.transfer && toWalletId == null) {
      throw ArgumentError('a transfer rule needs the destination wallet');
    }
    if (isCustom && customDates.isEmpty) {
      throw ArgumentError('pick at least one date');
    }

    final time =
        timeOfDay ??
        (isCustom
            ? '09:00'
            : '${_p2(startDate.hour)}:${_p2(startDate.minute)}');
    final dates = customDates.map(_ymd).toSet().toList()..sort();
    final endYmd = endDate == null ? null : _ymd(endDate);

    late final String startYmd;
    late final String nextYmd;
    if (isCustom) {
      startYmd = dates.first;
      nextYmd = dates.first;
    } else {
      startYmd = _ymd(startDate);
      nextYmd = firstAlreadyPosted
          ? _ymd(nextDate(startDate, frequency, intervalCount, startDate.day))
          : startYmd;
    }
    final finished = endYmd != null && nextYmd.compareTo(endYmd) > 0;

    final ruleId = await into(recurringRules).insert(
      RecurringRulesCompanion.insert(
        type: type,
        walletId: walletId,
        toWalletId: Value(toWalletId),
        categoryId: Value(type == TxType.transfer ? null : categoryId),
        amountMinor: amountMinor,
        feeMinor: Value(type == TxType.transfer ? feeMinor : 0),
        toAmountMinor: Value(type == TxType.transfer ? toAmountMinor : null),
        note: Value(note),
        description: Value(description),
        frequency: frequency,
        intervalCount: Value(intervalCount),
        startDate: startYmd,
        endDate: Value(endYmd),
        nextDueDate: nextYmd,
        timeOfDay: Value(time),
        isActive: Value(!finished),
      ),
    );

    if (isCustom) {
      await batch(
        (b) => b.insertAll(recurringRuleDates, [
          for (final d in dates)
            RecurringRuleDatesCompanion.insert(ruleId: ruleId, dueDate: d),
        ]),
      );
    }
    return ruleId;
  });

  Future<int> _postOccurrence(RecurringRule r, DateTime at) =>
      r.type == TxType.transfer
      ? addTransfer(
          fromWalletId: r.walletId,
          toWalletId: r.toWalletId!,
          amountMinor: r.amountMinor,
          feeMinor: r.feeMinor,
          toAmountMinor: r.toAmountMinor,
          occurredAt: at,
          note: r.note,
          description: r.description,
          recurringRuleId: r.id,
        )
      : addEntry(
          type: r.type,
          walletId: r.walletId,
          amountMinor: r.amountMinor,
          occurredAt: at,
          categoryId: r.categoryId,
          note: r.note,
          description: r.description,
          recurringRuleId: r.id,
        );

  Future<void> linkRecurringEntry(int entryId, int ruleId) =>
      (update(transactions)..where((entry) => entry.id.equals(entryId))).write(
        TransactionsCompanion(recurringRuleId: Value(ruleId)),
      );

  /// Posts every occurrence whose date AND time have arrived, including missed ones
  /// (catch-up, with their original dates). Call on app start and on resume.
  Future<int> postDueRecurring() async {
    final now = DateTime.now();
    final rules =
        await (select(recurringRules)..where(
              (r) =>
                  r.isActive.equals(true) &
                  r.nextDueDate.isSmallerOrEqualValue(_ymd(now)),
            ))
            .get();

    var posted = 0;
    for (final r in rules) {
      try {
        // One transaction per rule: a broken rule rolls back alone, the others still post.
        posted += await transaction(() async {
          final current =
              await (select(recurringRules)..where(
                    (rule) => rule.id.equals(r.id) & rule.isActive.equals(true),
                  ))
                  .getSingleOrNull();
          if (current == null) return 0;
          return _postRule(current, now);
        });
      } catch (_) {
        // Log it. The rule stays as it was and is retried on the next run.
      }
    }
    return posted;
  }

  /// Record just the occurrence the user confirmed. Re-read inside the same
  /// transaction as automatic posting so a stale dialog cannot pay the next bill.
  Future<bool> recordRecurringExpense(RecurringRule expected) =>
      transaction(() async {
        final current = await (select(
          recurringRules,
        )..where((rule) => rule.id.equals(expected.id))).getSingleOrNull();
        if (current == null ||
            current != expected ||
            !current.isActive ||
            current.type != TxType.expense) {
          return false;
        }
        final scheduled = _at(current.nextDueDate, current.timeOfDay);
        final posted = await _postRule(
          current,
          scheduled,
          recordedAt: DateTime.now(),
        );
        if (posted != 1) throw StateError('This payment is no longer due.');
        return true;
      });

  Future<int> _postRule(
    RecurringRule r,
    DateTime through, {
    DateTime? recordedAt,
  }) async {
    var posted = 0;
    Future<bool> post(DateTime at) async {
      if (recordedAt != null || r.type == TxType.income) {
        // Manual payment is checked by the interactive save.
        await _postOccurrence(r, recordedAt ?? at);
        return true;
      }
      try {
        await attachedDatabase.checkedWalletWrite({
          r.walletId,
        }, () => _postOccurrence(r, at));
        return true;
      } on WalletWarningException {
        // Keep this occurrence pending. Earlier affordable ones can commit.
        return false;
      }
    }

    if (r.frequency == RecurFreq.custom) {
      final dates =
          await (select(recurringRuleDates)
                ..where((d) => d.ruleId.equals(r.id) & d.isPosted.equals(false))
                ..orderBy([(d) => OrderingTerm.asc(d.dueDate)]))
              .get();

      String? nextPending;
      for (final d in dates) {
        final at = _at(d.dueDate, r.timeOfDay);
        if (at.isAfter(through)) {
          nextPending ??= d.dueDate;
          continue;
        }
        if (!await post(at)) {
          nextPending = d.dueDate;
          break;
        }
        await (update(recurringRuleDates)..where((x) => x.id.equals(d.id)))
            .write(const RecurringRuleDatesCompanion(isPosted: Value(true)));
        posted++;
      }
      await (update(recurringRules)..where((x) => x.id.equals(r.id))).write(
        RecurringRulesCompanion(
          isActive: Value(nextPending != null),
          nextDueDate: Value(nextPending ?? r.nextDueDate),
        ),
      );
      return posted;
    }

    final anchor = DateTime.parse(r.startDate).day;
    var due = DateTime.parse(r.nextDueDate);
    var active = true;

    while (true) {
      final ymd = _ymd(due);
      if (_at(ymd, r.timeOfDay).isAfter(through)) break;
      if (r.endDate != null && ymd.compareTo(r.endDate!) > 0) {
        active = false;
        break;
      }
      if (!await post(_at(ymd, r.timeOfDay))) break;
      posted++;
      due = nextDate(due, r.frequency, r.intervalCount, anchor);
    }
    if (r.endDate != null && _ymd(due).compareTo(r.endDate!) > 0) {
      active = false;
    }

    await (update(recurringRules)..where((x) => x.id.equals(r.id))).write(
      RecurringRulesCompanion(
        nextDueDate: Value(_ymd(due)),
        isActive: Value(active),
      ),
    );
    return posted;
  }

  // ---- manage rules ----
  Stream<List<RecurringRule>> watchRules({bool? active}) {
    final q = select(recurringRules)
      ..orderBy([(r) => OrderingTerm.asc(r.nextDueDate)]);
    if (active != null) q.where((r) => r.isActive.equals(active));
    return q.watch();
  }

  Stream<List<RecurringRuleDate>> watchRuleDates() =>
      select(recurringRuleDates).watch();

  /// Counts the scheduled occurrences up to and including [through].
  static int occurrenceCount(RecurringRule rule, DateTime through) {
    final start = DateTime.parse(rule.startDate);
    if (through.isBefore(start)) return 0;
    final interval = rule.intervalCount;
    final months =
        (through.year - start.year) * 12 + through.month - start.month;
    final days = DateTime.utc(
      through.year,
      through.month,
      through.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final steps = switch (rule.frequency) {
      RecurFreq.daily => days ~/ interval,
      RecurFreq.weekly => days ~/ (7 * interval),
      RecurFreq.yearly => months ~/ (12 * interval),
      _ => months ~/ interval,
    };
    final candidate = nextDate(
      start,
      rule.frequency,
      steps * interval,
      start.day,
    );
    return candidate.isAfter(through) ? steps : steps + 1;
  }

  /// Pause / resume. Resuming catches up what was missed while paused.
  Future<void> setRuleActive(int id, bool active) =>
      (update(recurringRules)..where((r) => r.id.equals(id))).write(
        RecurringRulesCompanion(isActive: Value(active)),
      );

  /// Posted transactions stay (their recurring_rule_id becomes null).
  Future<void> deleteRule(int id) =>
      (delete(recurringRules)..where((r) => r.id.equals(id))).go();

  // ═════════════════════════════ bookmarks ═════════════════════════════

  Stream<List<TxBookmark>> watchBookmarks() =>
      (select(txBookmarks)..orderBy([
            (b) => OrderingTerm.asc(b.sortOrder),
            (b) => OrderingTerm.desc(b.id),
          ]))
          .watch();

  Future<int> addBookmark({
    required String name,
    required TxType type,
    required int walletId,
    int? toWalletId,
    int? categoryId,
    required int amountMinor,
    int feeMinor = 0,
    String? note,
    String? description,
    String? installmentJson,
  }) {
    final isTransfer = type == TxType.transfer;
    if (isTransfer && toWalletId == null) {
      throw ArgumentError('a transfer bookmark needs the destination wallet');
    }
    final clean = name.trim();
    return into(txBookmarks).insert(
      TxBookmarksCompanion.insert(
        name: clean.length > 80 ? clean.substring(0, 80) : clean,
        type: type,
        walletId: walletId,
        toWalletId: Value(isTransfer ? toWalletId : null),
        categoryId: Value(isTransfer ? null : categoryId),
        amountMinor: amountMinor,
        feeMinor: Value(isTransfer ? feeMinor : 0),
        note: Value(note),
        description: Value(description),
        installmentJson: Value(type == TxType.expense ? installmentJson : null),
      ),
    );
  }

  /// Bookmark an existing transaction (for a "bookmark" button in the list or detail page).
  Future<int> bookmarkTransaction(int txId, {String? name}) =>
      transaction(() async {
        final t = await getEntry(txId);
        if (t == null) throw ArgumentError('transaction not found');
        if (t.bookmarkUnavailableReason case final reason?) {
          throw ArgumentError(reason);
        }
        final candidates =
            await (select(txBookmarks)..where(
                  (b) =>
                      b.type.equalsValue(t.type) &
                      b.walletId.equals(t.walletId!) &
                      b.amountMinor.equals(t.amountMinor),
                ))
                .get();
        final existing = candidates.where(t.matchesBookmark).firstOrNull;
        if (existing != null) return existing.id;
        final fallback = (t.note?.trim().isNotEmpty ?? false)
            ? t.note!.trim()
            : t.type.name;
        return addBookmark(
          name: name ?? fallback,
          type: t.type,
          walletId: t.walletId!,
          toWalletId: t.toWalletId,
          categoryId: t.categoryId,
          amountMinor: t.amountMinor,
          feeMinor: t.feeMinor,
          note: t.note,
          description: t.description,
        );
      });

  /// One tap: creates a new transaction from the bookmark, dated now (or [at]).
  Future<int> addFromBookmark(int id, {DateTime? at}) async {
    final b = await (select(
      txBookmarks,
    )..where((x) => x.id.equals(id))).getSingle();
    final when = at ?? DateTime.now();
    if (b.installmentJson != null) {
      throw StateError(
        'installment bookmarks must be applied through the form',
      );
    }
    return b.type == TxType.transfer
        ? addTransfer(
            fromWalletId: b.walletId,
            toWalletId: b.toWalletId!,
            amountMinor: b.amountMinor,
            feeMinor: b.feeMinor,
            occurredAt: when,
            note: b.note,
            description: b.description,
          )
        : addEntry(
            type: b.type,
            walletId: b.walletId,
            amountMinor: b.amountMinor,
            occurredAt: when,
            categoryId: b.categoryId,
            note: b.note,
            description: b.description,
          );
  }

  Future<void> renameBookmark(int id, String name) =>
      (update(txBookmarks)..where((b) => b.id.equals(id))).write(
        TxBookmarksCompanion(name: Value(name.trim())),
      );

  Future<void> deleteBookmark(int id) =>
      (delete(txBookmarks)..where((b) => b.id.equals(id))).go();
}
