import 'package:drift/drift.dart';

import '../app_database.dart';
import '../card_billing.dart';
import '../tables.dart';

part 'credit_cards_dao.g.dart';

/// Credit card extras: limit/usage, next statement/due dates, statements, reminders.
/// Installments live in PlansDao. A card is a wallet with type = credit_card.
@DriftAccessor(tables: [Wallets, Transactions, CardStatements, CardReminders])
class CreditCardsDao extends DatabaseAccessor<AppDatabase>
    with _$CreditCardsDaoMixin {
  CreditCardsDao(super.attachedDatabase);

  // ------------------------------------------------------------------ cards
  Stream<List<CreditCardSummary>> watchCards() {
    return customSelect(
      'SELECT w.id AS wallet_id, w.name, w.currency, w.icon_id, '
      'w.credit_limit_minor, w.statement_day, w.release_day, w.due_day, '
      'bal.statement_balance - bal.unbilled - bal.reserved AS balance_minor, bk.name AS bank_name, '
      'COALESCE(w.color, bk.color) AS color '
      'FROM wallets w '
      'JOIN ($walletBillingSql) bal ON bal.wallet_id = w.id '
      'LEFT JOIN banks bk ON bk.id = w.bank_id '
      "WHERE w.type = 'credit_card' AND w.is_archived = 0 "
      'ORDER BY w.sort_order, w.name',
      variables: [
        Variable.withString(toDbLocal(DateTime.now()).substring(0, 10)),
      ],
      readsFrom: {
        wallets,
        transactions,
        attachedDatabase.banks,
        attachedDatabase.paymentPlans,
        attachedDatabase.planPayments,
      },
    ).watch().map(
      (rows) => rows.map((r) {
        final balance = r.read<int>('balance_minor');
        return CreditCardSummary(
          walletId: r.read<int>('wallet_id'),
          name: r.read<String>('name'),
          bankName: r.readNullable<String>('bank_name'),
          currency: r.read<String>('currency'),
          iconId: r.readNullable<int>('icon_id'),
          color: r.readNullable<String>('color'),
          creditLimitMinor: r.readNullable<int>('credit_limit_minor'),
          statementDay: r.readNullable<int>('statement_day'),
          releaseDay: r.readNullable<int>('release_day'),
          dueDay: r.readNullable<int>('due_day'),
          balanceMinor: balance,
        );
      }).toList(),
    );
  }

  /// Next statement / release / due date of every active card.
  Stream<List<CardScheduleItem>> watchSchedule() {
    return customSelect(
      'SELECT s.wallet_id, w.name AS wallet_name, s.event, s.next_date, s.days_left '
      'FROM v_card_schedule s JOIN wallets w ON w.id = s.wallet_id '
      'ORDER BY s.next_date, w.name',
      readsFrom: {wallets},
    ).watch().map(
      (rows) => rows
          .map(
            (r) => CardScheduleItem(
              walletId: r.read<int>('wallet_id'),
              walletName: r.read<String>('wallet_name'),
              event: const CardEventConverter().fromSql(
                r.read<String>('event'),
              ),
              nextDate: r.read<String>('next_date'),
              daysLeft: r.read<int>('days_left'),
            ),
          )
          .toList(),
    );
  }

  // -------------------------------------------------------------- statements
  Stream<List<CardStatement>> watchStatements(int walletId) {
    return (select(cardStatements)
          ..where((t) => t.walletId.equals(walletId))
          ..orderBy([(t) => OrderingTerm.desc(t.dueDate)]))
        .watch();
  }

  /// Insert, or update when a statement with the same wallet + due date exists.
  Future<void> saveStatement({
    required int walletId,
    required String statementDate, // 'YYYY-MM-DD'
    required String dueDate,
    String? releaseDate,
    int? totalDueMinor,
    int? minDueMinor,
  }) {
    final c = CardStatementsCompanion.insert(
      walletId: walletId,
      statementDate: statementDate,
      dueDate: dueDate,
      releaseDate: Value(releaseDate),
      totalDueMinor: Value(totalDueMinor),
      minDueMinor: Value(minDueMinor),
    );
    return into(cardStatements).insert(
      c,
      onConflict: DoUpdate(
        (_) => c,
        target: [cardStatements.walletId, cardStatements.dueDate],
      ),
    );
  }

  Future<void> setStatementPaid(int statementId, bool paid) =>
      (update(cardStatements)..where((t) => t.id.equals(statementId))).write(
        CardStatementsCompanion(
          isPaid: Value(paid),
          paidAt: Value(paid ? toDbLocal(DateTime.now()) : null),
        ),
      );

  Future<void> deleteStatement(int id) =>
      (delete(cardStatements)..where((t) => t.id.equals(id))).go();

  // --------------------------------------------------------------- reminders
  Stream<List<CardAlert>> watchPaymentAlerts({DateTime? asOf}) {
    final now = asOf ?? DateTime.now();
    final today = toDbLocal(now).substring(0, 10);
    return customSelect(
      '''
      SELECT b.*, r.days_before, r.remind_time
      FROM card_reminders r JOIN ($walletBillingSql) b ON b.wallet_id = r.wallet_id
      WHERE r.event = 'due' AND r.is_enabled = 1 AND b.is_archived = 0
        AND b.closed IS NOT NULL AND b.due_day IS NOT NULL
      ''',
      variables: [Variable.withString(today)],
      readsFrom: {
        wallets,
        cardReminders,
        transactions,
        attachedDatabase.paymentPlans,
        attachedDatabase.planPayments,
      },
    ).watch().asyncMap((rows) async {
      final alerts = <CardAlert>[];
      final changes = <int, List<CardMovement>>{};
      for (final r in rows) {
        final id = r.read<int>('wallet_id');
        final closed = r.read<String>('closed');
        changes[id] ??= await _upcomingMovements(id, closed, today);
        alerts.addAll(
          projectedCardAlerts(
            now: asOf ?? DateTime.now(),
            walletId: id,
            name: r.read<String>('name'),
            lastClose: DateTime.parse(closed),
            statementDay: r.read<int>('statement_day'),
            dueDay: r.read<int>('due_day'),
            statementBalance: r.read<int>('statement_balance'),
            daysBefore: r.read<int>('days_before'),
            time: r.read<String>('remind_time'),
            movements: changes[id]!,
          ),
        );
      }
      return alerts..sort((a, b) => a.at.compareTo(b.at));
    });
  }

  // The statement snapshot already includes credits up to today. Add only
  // unbilled purchases, future credits and still-unposted installments.
  Future<List<CardMovement>> _upcomingMovements(
    int id,
    String closed,
    String today,
  ) =>
      customSelect(
            '''
      SELECT date(occurred_at) AS day, amount_minor + fee_minor AS debit, 0 AS credit
      FROM transactions WHERE wallet_id = ?1 AND type <> 'income'
        AND occurred_at >= date(?2, '+1 day')
      UNION ALL SELECT date(occurred_at), 0, amount_minor FROM transactions
        WHERE wallet_id = ?1 AND type = 'income' AND occurred_at >= date(?3, '+1 day')
      UNION ALL SELECT date(occurred_at), 0, coalesce(to_amount_minor, amount_minor)
        FROM transactions WHERE to_wallet_id = ?1 AND occurred_at >= date(?3, '+1 day')
      UNION ALL SELECT due_date, total_minor, 0 FROM ($pendingCardInstallments)
        WHERE wallet_id = ?1
    ''',
            variables: [
              Variable.withInt(id),
              Variable.withString(closed),
              Variable.withString(today),
            ],
          )
          .map(
            (r) => (
              date: DateTime.parse(r.read<String>('day')),
              debit: r.read<int>('debit'),
              credit: r.read<int>('credit'),
            ),
          )
          .get();

  Future<void> setDueReminders(int walletId, Set<int> days) =>
      transaction(() async {
        await (delete(cardReminders)..where(
              (r) =>
                  r.walletId.equals(walletId) &
                  r.event.equalsValue(CardEvent.due),
            ))
            .go();
        for (final day in days) {
          await saveReminder(
            walletId: walletId,
            event: CardEvent.due,
            daysBefore: day,
          );
        }
      });

  Stream<List<CardReminder>> watchReminders(int walletId) {
    return (select(cardReminders)
          ..where((t) => t.walletId.equals(walletId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.event),
            (t) => OrderingTerm.asc(t.daysBefore),
          ]))
        .watch();
  }

  Future<void> saveReminder({
    required int walletId,
    required CardEvent event,
    int daysBefore = 0,
    String remindTime = '09:00',
    bool isEnabled = true,
  }) {
    final c = CardRemindersCompanion.insert(
      walletId: walletId,
      event: event,
      daysBefore: Value(daysBefore),
      remindTime: Value(remindTime),
      isEnabled: Value(isEnabled),
    );
    return into(cardReminders).insert(
      c,
      onConflict: DoUpdate(
        (_) => c,
        target: [
          cardReminders.walletId,
          cardReminders.event,
          cardReminders.daysBefore,
        ],
      ),
    );
  }

  Future<void> setReminderEnabled(int id, bool enabled) =>
      (update(cardReminders)..where((t) => t.id.equals(id))).write(
        CardRemindersCompanion(isEnabled: Value(enabled)),
      );

  Future<void> deleteReminder(int id) =>
      (delete(cardReminders)..where((t) => t.id.equals(id))).go();

  /// Reminders whose trigger date has arrived and were not notified for this event date.
  Future<List<DueReminder>> dueReminders() async {
    final rows = await customSelect(
      'SELECT reminder_id, wallet_id, wallet_name, bank_name, event, '
      'event_date, days_before, remind_time, days_left FROM v_card_reminders_due',
      readsFrom: {cardReminders, wallets},
    ).get();
    return rows
        .map(
          (r) => DueReminder(
            reminderId: r.read<int>('reminder_id'),
            walletId: r.read<int>('wallet_id'),
            walletName: r.read<String>('wallet_name'),
            bankName: r.readNullable<String>('bank_name'),
            event: const CardEventConverter().fromSql(r.read<String>('event')),
            eventDate: r.read<String>('event_date'),
            daysBefore: r.read<int>('days_before'),
            remindTime: r.read<String>('remind_time'),
            daysLeft: r.read<int>('days_left'),
          ),
        )
        .toList();
  }

  /// Call after showing the notification so it does not fire again for this date.
  Future<void> markNotified(int reminderId, String eventDate) =>
      (update(cardReminders)..where((t) => t.id.equals(reminderId))).write(
        CardRemindersCompanion(lastNotifiedEvent: Value(eventDate)),
      );
}
