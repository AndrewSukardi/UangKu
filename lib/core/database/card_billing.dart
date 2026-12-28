/// Calendar days from the card agreement, shortened for February etc.
DateTime cardDay(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0);
  return day >= last.day ? last : DateTime(year, month, day);
}

DateTime statementForCharge(DateTime charge, int statementDay) {
  final closing = cardDay(charge.year, charge.month, statementDay);
  return charge.day <= closing.day
      ? closing
      : cardDay(charge.year, charge.month + 1, statementDay);
}

DateTime dueForStatement(DateTime statement, int dueDay) {
  final due = cardDay(statement.year, statement.month, dueDay);
  return due.isAfter(statement)
      ? due
      : cardDay(statement.year, statement.month + 1, dueDay);
}

typedef CardAlert = ({int walletId, String name, DateTime due, DateTime at});
typedef CardMovement = ({DateTime date, int debit, int credit});

/// Allow the OS to deliver alerts while the app is closed. Rebuild whenever
/// the ledger changes, including when a payment settles the current bill.
Iterable<CardAlert> projectedCardAlerts({
  required DateTime now,
  required int walletId,
  required String name,
  required int statementDay,
  required int dueDay,
  required DateTime lastClose,
  required int statementBalance,
  required List<CardMovement> movements,
  required int daysBefore,
  required String time,
}) sync* {
  final parts = time.split(':').map(int.parse).toList();
  for (var month = 0; month <= 12; month++) {
    final close = cardDay(
      lastClose.year,
      lastClose.month + month,
      statementDay,
    );
    final due = dueForStatement(close, dueDay);
    final at = DateTime(
      due.year,
      due.month,
      due.day - daysBefore,
      parts[0],
      parts[1],
    );
    if (!at.isAfter(now)) continue;
    var balance = statementBalance;
    for (final movement in movements) {
      if (!movement.date.isAfter(close)) balance -= movement.debit;
      if (!movement.date.isAfter(at)) balance += movement.credit;
    }
    if (balance < 0) yield (walletId: walletId, name: name, due: due, at: at);
  }
}

/// Unposted principal occupies the limit until each installment replaces
/// its share with a posted charge. Never reserve future interest or fees.
const pendingCardInstallments = '''
SELECT pl.wallet_id, pl.start_date, p.plan_id, p.seq, p.due_date, p.principal_minor, p.total_minor
FROM plan_payments p JOIN payment_plans pl ON pl.id = p.plan_id
WHERE pl.kind = 'card_installment' AND pl.is_cancelled = 0
  AND p.skip_automatic_posting = 0
  AND NOT EXISTS (SELECT 1 FROM transactions t WHERE t.plan_payment_id = p.id)
''';

/// [today] is a local YYYY-MM-DD. Keep timestamps indexable by comparing
/// with midnight on the following day. The ledger stores local wall time.
/// Cards without a statement day retain the legacy outstanding-balance mode.
const walletBillingSql =
    '''
WITH clock AS (SELECT ? AS today),
cycles AS (
  SELECT w.id, today, date(today, 'start of month',
    CASE WHEN CAST(strftime('%d', today) AS INTEGER) >= w.statement_day
           OR today = date(today, 'start of month', '+1 month', '-1 day')
         THEN '+0 months' ELSE '-1 month' END) AS month_start
  FROM wallets w CROSS JOIN clock WHERE w.type = 'credit_card'
),
cards AS (
  SELECT c.id, today, w.initial_balance_minor,
    min(date(month_start, '+1 month', '-1 day'),
        date(month_start, '+' || (w.statement_day - 1) || ' days')) AS closed
  FROM cycles c JOIN wallets w ON w.id = c.id
)
SELECT b.*, w.is_emergency, w.statement_day, w.due_day, c.closed,
  CASE WHEN c.id IS NOT NULL THEN c.initial_balance_minor
    + coalesce((SELECT sum(CASE WHEN t.type = 'income' THEN t.amount_minor
                         WHEN t.occurred_at < date(coalesce(c.closed,c.today), '+1 day')
                         THEN -(t.amount_minor + t.fee_minor) ELSE 0 END)
      FROM transactions t WHERE t.wallet_id = c.id
      AND t.occurred_at < date(c.today, '+1 day')), 0)
    + coalesce((SELECT sum(coalesce(t.to_amount_minor, t.amount_minor))
      FROM transactions t WHERE t.to_wallet_id = c.id
      AND t.occurred_at < date(c.today, '+1 day')), 0)
  END AS statement_balance,
  CASE WHEN c.closed IS NOT NULL THEN coalesce((
    SELECT sum(t.amount_minor + t.fee_minor) FROM transactions t
    WHERE t.wallet_id = c.id AND t.type <> 'income'
      AND t.occurred_at >= date(c.closed, '+1 day')
      AND t.occurred_at < date(c.today, '+1 day')), 0)
  ELSE 0 END AS unbilled,
  CASE WHEN c.id IS NOT NULL THEN coalesce((
    SELECT sum(p.principal_minor) FROM ($pendingCardInstallments) p
    WHERE p.wallet_id = c.id AND p.start_date <= c.today), 0)
  ELSE 0 END AS reserved
FROM v_wallet_balance b JOIN wallets w ON w.id = b.wallet_id
LEFT JOIN cards c ON c.id = b.wallet_id
''';
