// Additional schema objects installed once after Drift creates the tables.
const schemaSql = [..._indexSql, ..._triggerSql, ..._viewSql];

// Schema this file matches: wallets carry the credit-card fields (credit_limit_minor,
// statement_day, release_day, due_day), card_statements / card_reminders point at wallet_id,
// loans + card installments live in payment_plans / plan_payments, and a transaction
// links to them with plan_id / plan_payment_id. "Paid" is never stored: it is the sum of
// the transactions that carry plan_payment_id.

const _assetDateIndex = r'''
CREATE INDEX ix_asset_purchases_date ON asset_purchases(purchased_on DESC, id DESC)
''';
const _assetTransactionIndex = r'''
CREATE UNIQUE INDEX ux_asset_purchase_transaction ON asset_purchases(transaction_id)
WHERE transaction_id IS NOT NULL
''';
const _assetTouchTrigger = r'''
CREATE TRIGGER trg_asset_purchases_touch AFTER UPDATE ON asset_purchases
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE asset_purchases SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''';

/// Indexes (incl. partial / expression indexes).
const List<String> _indexSql = [
  _assetDateIndex,
  _assetTransactionIndex,
  r'''
CREATE UNIQUE INDEX ux_icons_kind_value ON icons(kind, value) WHERE value IS NOT NULL
''',
  r'''
CREATE INDEX ix_banks_sort ON banks(is_archived, type, sort_order, name)
''',
  r'''
CREATE UNIQUE INDEX ux_wallets_name_active ON wallets(lower(name)) WHERE is_archived = 0
''',
  r'''
CREATE INDEX ix_wallets_sort ON wallets(is_archived, sort_order)
''',
  r'''
CREATE INDEX ix_wallets_bank ON wallets(bank_id) WHERE bank_id IS NOT NULL
''',
  r'''
CREATE INDEX ix_wallet_reconciliations_wallet_date ON wallet_reconciliations(wallet_id, created_at, id)
''',
  r'''
CREATE UNIQUE INDEX ux_categories_name ON categories(COALESCE(parent_id,0), lower(name), type)
''',
  r'''
CREATE INDEX ix_categories_parent ON categories(parent_id)
''',
  r'''
CREATE INDEX ix_tx_wallet_date   ON transactions(wallet_id, occurred_at)
''',
  r'''
CREATE INDEX ix_tx_towallet      ON transactions(to_wallet_id) WHERE to_wallet_id IS NOT NULL
''',
  r'''
CREATE INDEX ix_tx_category_date ON transactions(category_id, occurred_at)
''',
  r'''
CREATE INDEX ix_tx_date          ON transactions(occurred_at)
''',
  // Plan history + "how much is paid on this month": both join on these.
  r'''
CREATE INDEX ix_tx_plan          ON transactions(plan_id) WHERE plan_id IS NOT NULL
''',
  r'''
CREATE INDEX ix_tx_plan_payment  ON transactions(plan_payment_id) WHERE plan_payment_id IS NOT NULL
''',
  r'''
CREATE INDEX ix_budgets_category ON budgets(category_id)
''',
  r'''
CREATE INDEX ix_plans_kind       ON payment_plans(is_cancelled, kind)
''',
  r'''
CREATE INDEX ix_plans_wallet     ON payment_plans(wallet_id) WHERE wallet_id IS NOT NULL
''',
  // (plan_id, seq) is already indexed by the UNIQUE key of plan_payments.
  r'''
CREATE INDEX ix_plan_payments_due ON plan_payments(due_date)
''',
  // card_statements (wallet_id, due_date) and card_reminders (wallet_id, event, days_before)
  // are already indexed by their UNIQUE keys.
  r'''
CREATE INDEX ix_tx_recurring ON transactions(recurring_rule_id) WHERE recurring_rule_id IS NOT NULL
''',
  r'''
CREATE INDEX ix_recurring_due ON recurring_rules(is_active, next_due_date)
''',
];

/// Triggers: type rules, card/plan/bank rules, protect built-ins, updated_at.
const List<String> _triggerSql = [
  r'''
CREATE TRIGGER trg_icons_protect_builtin
BEFORE DELETE ON icons
WHEN OLD.is_builtin = 1
BEGIN
    SELECT RAISE(ABORT, 'built-in icons cannot be deleted');
END
''',
  r'''
CREATE TRIGGER trg_banks_protect_builtin
BEFORE DELETE ON banks
WHEN OLD.is_builtin = 1
BEGIN
    SELECT RAISE(ABORT, 'built-in banks cannot be deleted (archive them instead)');
END
''',
  r'''
CREATE TRIGGER trg_wallets_bank_type_ins
BEFORE INSERT ON wallets
WHEN NEW.bank_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'e-wallets need an e-wallet provider; bank accounts and cards need a bank')
    WHERE (NEW.type = 'ewallet' AND (SELECT type FROM banks WHERE id = NEW.bank_id) <> 'ewallet')
       OR (NEW.type IN ('bank','savings','credit_card') AND (SELECT type FROM banks WHERE id = NEW.bank_id) = 'ewallet');
END
''',
  r'''
CREATE TRIGGER trg_wallets_bank_type_upd
BEFORE UPDATE OF bank_id, type ON wallets
WHEN NEW.bank_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'e-wallets need an e-wallet provider; bank accounts and cards need a bank')
    WHERE (NEW.type = 'ewallet' AND (SELECT type FROM banks WHERE id = NEW.bank_id) <> 'ewallet')
       OR (NEW.type IN ('bank','savings','credit_card') AND (SELECT type FROM banks WHERE id = NEW.bank_id) = 'ewallet');
END
''',
  r'''
CREATE TRIGGER trg_categories_parent_type_ins
BEFORE INSERT ON categories
WHEN NEW.parent_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'child category type must equal parent type')
    WHERE (SELECT type FROM categories WHERE id = NEW.parent_id) <> NEW.type;
END
''',
  r'''
CREATE TRIGGER trg_tx_category_type_ins
BEFORE INSERT ON transactions
WHEN NEW.category_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'category type does not match transaction type')
    WHERE (SELECT type FROM categories WHERE id = NEW.category_id) <> NEW.type;
END
''',
  r'''
CREATE TRIGGER trg_tx_category_type_upd
BEFORE UPDATE OF category_id, type ON transactions
WHEN NEW.category_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'category type does not match transaction type')
    WHERE (SELECT type FROM categories WHERE id = NEW.category_id) <> NEW.type;
END
''',
  r'''
CREATE TRIGGER trg_tx_transfer_currency_ins
BEFORE INSERT ON transactions
WHEN NEW.type = 'transfer'
BEGIN
    SELECT RAISE(ABORT, 'cross-currency transfer requires to_amount_minor')
    WHERE NEW.to_amount_minor IS NULL
      AND (SELECT currency FROM wallets WHERE id = NEW.wallet_id)
       <> (SELECT currency FROM wallets WHERE id = NEW.to_wallet_id);
END
''',
  // Statements and reminders only make sense on a credit card wallet.
  r'''
CREATE TRIGGER trg_card_statements_wallet_type
BEFORE INSERT ON card_statements
BEGIN
    SELECT RAISE(ABORT, 'wallet must be of type credit_card')
    WHERE (SELECT type FROM wallets WHERE id = NEW.wallet_id) <> 'credit_card';
END
''',
  r'''
CREATE TRIGGER trg_card_reminders_wallet_type
BEFORE INSERT ON card_reminders
BEGIN
    SELECT RAISE(ABORT, 'wallet must be of type credit_card')
    WHERE (SELECT type FROM wallets WHERE id = NEW.wallet_id) <> 'credit_card';
END
''',
  // A plan: card installments sit on a credit card wallet; only they can have a category
  // (loans move income AND expense money, one category cannot match both).
  r'''
CREATE TRIGGER trg_plans_rules_ins
BEFORE INSERT ON payment_plans
BEGIN
    SELECT RAISE(ABORT, 'card installments must belong to a credit_card wallet')
    WHERE NEW.kind = 'card_installment'
      AND (SELECT type FROM wallets WHERE id = NEW.wallet_id) <> 'credit_card';
    SELECT RAISE(ABORT, 'only card installments can have a category, and it must be an expense category')
    WHERE NEW.category_id IS NOT NULL
      AND (NEW.kind <> 'card_installment'
           OR (SELECT type FROM categories WHERE id = NEW.category_id) <> 'expense');
END
''',
  // A transaction that carries plan_id / plan_payment_id must fit the plan.
  //   payment      (plan_payment_id set): debt + card = expense, receivable = income
  //   disbursement (plan_id only):        debt = income, receivable = expense, card = none
  r'''
CREATE TRIGGER trg_tx_plan_rules_ins
BEFORE INSERT ON transactions
WHEN NEW.plan_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'card installments require a wallet')
    WHERE NEW.wallet_id IS NULL
      AND (SELECT kind FROM payment_plans WHERE id = NEW.plan_id) = 'card_installment';
    SELECT RAISE(ABORT, 'wallet currency must match plan currency')
    WHERE (SELECT currency FROM wallets WHERE id = NEW.wallet_id)
       <> (SELECT currency FROM payment_plans WHERE id = NEW.plan_id);
    SELECT RAISE(ABORT, 'payment does not belong to this plan')
    WHERE NEW.plan_payment_id IS NOT NULL
      AND (SELECT plan_id FROM plan_payments WHERE id = NEW.plan_payment_id) <> NEW.plan_id;
    SELECT RAISE(ABORT, 'payment direction does not match plan kind (debt/card = expense, receivable = income)')
    WHERE NEW.plan_payment_id IS NOT NULL
      AND NEW.type <> (SELECT CASE kind WHEN 'receivable' THEN 'income' ELSE 'expense' END
                         FROM payment_plans WHERE id = NEW.plan_id);
    SELECT RAISE(ABORT, 'card installments have no disbursement')
    WHERE NEW.plan_payment_id IS NULL
      AND (SELECT kind FROM payment_plans WHERE id = NEW.plan_id) = 'card_installment';
    SELECT RAISE(ABORT, 'disbursement direction does not match plan kind (debt = income, receivable = expense)')
    WHERE NEW.plan_payment_id IS NULL
      AND NEW.type <> (SELECT CASE kind WHEN 'debt' THEN 'income' ELSE 'expense' END
                         FROM payment_plans WHERE id = NEW.plan_id);
END
''',
  r'''
CREATE TRIGGER trg_tx_plan_rules_upd
BEFORE UPDATE OF plan_id, plan_payment_id, type, wallet_id ON transactions
WHEN NEW.plan_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'card installments require a wallet')
    WHERE NEW.wallet_id IS NULL
      AND (SELECT kind FROM payment_plans WHERE id = NEW.plan_id) = 'card_installment';
    SELECT RAISE(ABORT, 'wallet currency must match plan currency')
    WHERE (SELECT currency FROM wallets WHERE id = NEW.wallet_id)
       <> (SELECT currency FROM payment_plans WHERE id = NEW.plan_id);
    SELECT RAISE(ABORT, 'payment does not belong to this plan')
    WHERE NEW.plan_payment_id IS NOT NULL
      AND (SELECT plan_id FROM plan_payments WHERE id = NEW.plan_payment_id) <> NEW.plan_id;
    SELECT RAISE(ABORT, 'payment direction does not match plan kind (debt/card = expense, receivable = income)')
    WHERE NEW.plan_payment_id IS NOT NULL
      AND NEW.type <> (SELECT CASE kind WHEN 'receivable' THEN 'income' ELSE 'expense' END
                         FROM payment_plans WHERE id = NEW.plan_id);
    SELECT RAISE(ABORT, 'card installments have no disbursement')
    WHERE NEW.plan_payment_id IS NULL
      AND (SELECT kind FROM payment_plans WHERE id = NEW.plan_id) = 'card_installment';
    SELECT RAISE(ABORT, 'disbursement direction does not match plan kind (debt = income, receivable = expense)')
    WHERE NEW.plan_payment_id IS NULL
      AND NEW.type <> (SELECT CASE kind WHEN 'debt' THEN 'income' ELSE 'expense' END
                         FROM payment_plans WHERE id = NEW.plan_id);
END
''',
  // updated_at stays in sync on every UPDATE (see HasUpdatedAt).
  _assetTouchTrigger,
  r'''
CREATE TRIGGER trg_banks_touch AFTER UPDATE ON banks
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE banks SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_wallets_touch AFTER UPDATE ON wallets
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE wallets SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_categories_touch AFTER UPDATE ON categories
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE categories SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_transactions_touch AFTER UPDATE ON transactions
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE transactions SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_budgets_touch AFTER UPDATE ON budgets
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE budgets SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_plans_touch AFTER UPDATE ON payment_plans
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE payment_plans SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  r'''
CREATE TRIGGER trg_recurring_touch AFTER UPDATE ON recurring_rules
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE recurring_rules SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
  // A bad category would make every generated transaction fail, so catch it when the rule is saved.
  r'''
CREATE TRIGGER trg_recurring_category_type_ins
BEFORE INSERT ON recurring_rules
WHEN NEW.category_id IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'category type does not match rule type')
    WHERE (SELECT type FROM categories WHERE id = NEW.category_id) <> NEW.type;
END
''',
  r'''
CREATE TRIGGER trg_bookmarks_touch AFTER UPDATE ON tx_bookmarks
WHEN NEW.updated_at = OLD.updated_at
BEGIN UPDATE tx_bookmarks SET updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id = NEW.id; END
''',
];

/// Views: balances, net worth, budgets, card dates, payment plans.
const List<String> _viewSql = [
  r'''
CREATE VIEW v_wallet_balance AS
SELECT  w.id AS wallet_id, w.name, w.type, w.currency, w.icon_id,
        COALESCE(w.color, (SELECT b.color FROM banks b WHERE b.id = w.bank_id)) AS color,
        w.is_archived, w.include_in_total,
        w.initial_balance_minor
        + COALESCE((SELECT SUM(CASE t.type
                                 WHEN 'income' THEN t.amount_minor
                                 ELSE -(t.amount_minor + t.fee_minor)
                               END)
                      FROM transactions t WHERE t.wallet_id = w.id), 0)
        + COALESCE((SELECT SUM(COALESCE(t.to_amount_minor, t.amount_minor))
                      FROM transactions t WHERE t.to_wallet_id = w.id), 0)
        AS balance_minor
FROM wallets w
''',
  r'''
CREATE VIEW v_net_worth AS
SELECT currency, SUM(balance_minor) AS total_minor
FROM v_wallet_balance
WHERE is_archived = 0 AND include_in_total = 1
GROUP BY currency
''',
  r'''
CREATE VIEW v_wallet_ui AS
SELECT w.*, i.kind AS icon_kind, i.value AS icon_value, i.image AS icon_image, i.mime_type AS icon_mime,
       b.name AS bank_name, b.short_name AS bank_short_name, b.type AS bank_type,
       b.color AS bank_color, b.icon_id AS bank_icon_id, COALESCE(w.color, b.color) AS display_color,
       b.logo_asset AS bank_logo_asset, b.logo_svg AS bank_logo_svg
FROM wallets w
LEFT JOIN icons i ON i.id = w.icon_id
LEFT JOIN banks b ON b.id = w.bank_id
''',
  r'''
CREATE VIEW v_category_ui AS
SELECT c.*, p.name AS parent_name, i.kind AS icon_kind, i.value AS icon_value,
       i.image AS icon_image, i.mime_type AS icon_mime
FROM categories c
LEFT JOIN categories p ON p.id = c.parent_id
LEFT JOIN icons i      ON i.id = c.icon_id
''',
  _budgetWalletProgressViewSql,
  // Next statement / release / due date of every active credit card wallet.
  // A day left blank on the wallet simply produces no row. Day 31 is clamped to month end.
  r'''
CREATE VIEW v_card_schedule AS
WITH base AS (
    SELECT date('now','localtime') AS today,
           date('now','localtime','start of month') AS m0,
           date('now','localtime','start of month','+1 month') AS m1
),
ev AS (
    SELECT id AS wallet_id, 'statement' AS event, statement_day AS day
    FROM wallets
    WHERE type = 'credit_card' AND is_archived = 0 AND statement_day IS NOT NULL
    UNION ALL
    SELECT id, 'release', COALESCE(release_day, statement_day)
    FROM wallets
    WHERE type = 'credit_card' AND is_archived = 0 AND COALESCE(release_day, statement_day) IS NOT NULL
    UNION ALL
    SELECT id, 'due', due_day
    FROM wallets
    WHERE type = 'credit_card' AND is_archived = 0 AND due_day IS NOT NULL
),
cand AS (
    SELECT ev.wallet_id, ev.event, b.today,
           date(b.m0, '+' || (MIN(ev.day, CAST(strftime('%d', date(b.m0,'+1 month','-1 day')) AS INTEGER)) - 1) || ' days') AS this_month,
           date(b.m1, '+' || (MIN(ev.day, CAST(strftime('%d', date(b.m1,'+1 month','-1 day')) AS INTEGER)) - 1) || ' days') AS next_month
    FROM ev, base b
)
SELECT wallet_id, event,
       CASE WHEN this_month >= today THEN this_month ELSE next_month END AS next_date,
       CAST(julianday(CASE WHEN this_month >= today THEN this_month ELSE next_month END) - julianday(today) AS INTEGER) AS days_left
FROM cand
''',
  r'''
CREATE VIEW v_card_reminders_due AS
SELECT  r.id AS reminder_id, r.wallet_id, w.name AS wallet_name, b.name AS bank_name,
        r.event, s.next_date AS event_date, r.days_before, r.remind_time,
        date(s.next_date, '-' || r.days_before || ' days') AS trigger_date,
        s.days_left
FROM card_reminders r
JOIN wallets w         ON w.id = r.wallet_id AND w.is_archived = 0
LEFT JOIN banks b      ON b.id = w.bank_id
JOIN v_card_schedule s ON s.wallet_id = r.wallet_id AND s.event = r.event
WHERE r.is_enabled = 1
  AND date(s.next_date, '-' || r.days_before || ' days') <= date('now','localtime')
  AND COALESCE(r.last_notified_event,'') <> s.next_date
  AND NOT (r.event = 'due' AND EXISTS (
        SELECT 1 FROM card_statements cs
        WHERE cs.wallet_id = r.wallet_id AND cs.due_date = s.next_date AND cs.is_paid = 1))
''',
  // ---- payment plans (loans + card installments) --------------------------------
  // One row per monthly payment, with what is paid on it so far.
  r'''
CREATE VIEW v_plan_payment_status AS
SELECT  pp.id AS payment_id, pp.plan_id, pp.seq, pp.due_date,
        pp.principal_minor, pp.interest_minor, pp.fee_minor, pp.total_minor,
        COALESCE(SUM(t.amount_minor), 0)                                  AS paid_minor,
        MAX(pp.total_minor - COALESCE(SUM(t.amount_minor), 0), 0)         AS remaining_minor,
        CASE WHEN COALESCE(SUM(t.amount_minor), 0) >= pp.total_minor
             THEN 1 ELSE 0 END                                            AS is_paid,
        MAX(t.occurred_at)                                                AS last_paid_at
FROM plan_payments pp
LEFT JOIN transactions t ON t.plan_payment_id = pp.id
GROUP BY pp.id
''',
  // One row per plan (all payment_plans columns + progress).
  r'''
CREATE VIEW v_plan_progress AS
SELECT  pl.*, w.name AS wallet_name,
        COUNT(s.payment_id)                          AS installments_total,
        COALESCE(SUM(s.is_paid), 0)                  AS installments_paid,
        COALESCE(SUM(s.total_minor), 0)              AS total_payable_minor,
        COALESCE(SUM(s.interest_minor), 0)           AS total_interest_minor,
        COALESCE(SUM(s.fee_minor), 0)                AS total_fee_minor,
        COALESCE(SUM(s.paid_minor), 0)               AS paid_minor,
        COALESCE(SUM(s.remaining_minor), 0)          AS remaining_minor,
        MIN(CASE WHEN s.is_paid = 0 THEN s.due_date END) AS next_due_date,
        (SELECT s2.remaining_minor FROM v_plan_payment_status s2
          WHERE s2.plan_id = pl.id AND s2.is_paid = 0
          ORDER BY s2.seq LIMIT 1)                   AS next_due_minor
FROM payment_plans pl
LEFT JOIN wallets w ON w.id = pl.wallet_id
LEFT JOIN v_plan_payment_status s ON s.plan_id = pl.id
GROUP BY pl.id
''',
  // Unpaid payments of live plans, overdue ones included. Home screen / notifications.
  r'''
CREATE VIEW v_plan_due_soon AS
SELECT  s.payment_id, s.plan_id, pl.name AS plan_name, pl.kind, pl.currency, pl.counterparty,
        pl.wallet_id, w.name AS wallet_name, s.seq, pl.term_months, s.due_date, s.remaining_minor,
        CAST(julianday(s.due_date) - julianday(date('now','localtime')) AS INTEGER) AS days_left,
        CASE WHEN s.due_date < date('now','localtime') THEN 1 ELSE 0 END AS is_overdue
FROM v_plan_payment_status s
JOIN payment_plans pl ON pl.id = s.plan_id AND pl.is_cancelled = 0
LEFT JOIN wallets w   ON w.id = pl.wallet_id
WHERE s.is_paid = 0
ORDER BY s.due_date, s.seq
''',
  // "How much is already locked in each coming month" (what you still have to pay).
  r'''
CREATE VIEW v_plan_monthly_load AS
SELECT  substr(s.due_date, 1, 7) AS month, pl.currency,
        SUM(s.remaining_minor) AS total_minor, COUNT(*) AS payments
FROM v_plan_payment_status s
JOIN payment_plans pl ON pl.id = s.plan_id
WHERE pl.is_cancelled = 0 AND pl.kind <> 'receivable' AND s.is_paid = 0
GROUP BY month, pl.currency
ORDER BY month
''',
  r'''
CREATE VIEW v_net_worth_with_loans AS
SELECT currency, SUM(amount) AS total_minor FROM (
    SELECT currency, total_minor AS amount FROM v_net_worth
    UNION ALL
    SELECT currency,
           CASE kind WHEN 'receivable' THEN remaining_minor ELSE -remaining_minor END
    FROM v_plan_progress
    WHERE is_cancelled = 0 AND kind IN ('debt', 'receivable')
)
GROUP BY currency
''',
];

// Both live budget cycles and Analytics use the same wallet and category scope.
const _budgetScopes = r'''
WITH RECURSIVE
cat_tree(root_id, id) AS (
    SELECT id, id FROM categories
    UNION ALL
    SELECT ct.root_id, c.id FROM categories c JOIN cat_tree ct ON c.parent_id = ct.id
),
selected_wallets AS (
    SELECT budget_id, COALESCE(group_concat(wallet_id), '') AS wallet_ids
    FROM budget_wallets
    GROUP BY budget_id
),
''';

const String _budgetWalletProgressViewSql =
    '''
CREATE VIEW v_budget_wallet_progress AS
$_budgetScopes
today(d) AS (SELECT date('now','localtime')),
$_budgetCycle
r AS (SELECT * FROM cycles),
charges AS (SELECT * FROM transactions),
$_budgetSpending
''';

// Evaluate the proposed expense in its own cycle, including backdated entries.
// Use the same scope predicate for the proposal and the recorded expenses.
const String budgetExpenseProgressSql =
    '''
$_budgetScopes
today(d) AS (SELECT date(?)),
$_budgetCycle
r AS (
    SELECT r.* FROM cycles r
    CROSS JOIN (SELECT ? AS wallet_id, ? AS category_id) tx
    JOIN wallets w ON w.id = tx.wallet_id
    WHERE (r.is_combined OR w.currency = r.currency)
      $_budgetScopeMatch
),
charges AS (SELECT * FROM transactions),
$_budgetSpending
''';

const _budgetCycle = r'''
b AS (
    SELECT bd.*, sw.wallet_ids,
           CASE bd.period
             WHEN 'weekly'  THEN date(t.d, '-' || ((CAST(strftime('%w', t.d) AS INTEGER) + 6) % 7) || ' days')
             WHEN 'yearly'  THEN date(t.d, 'start of year')
             ELSE CASE WHEN CAST(strftime('%d', t.d) AS INTEGER) >= bd.start_day
                       THEN date(t.d, 'start of month', '+' || (bd.start_day - 1) || ' days')
                       ELSE date(t.d, 'start of month', '-1 month', '+' || (bd.start_day - 1) || ' days')
                  END
           END AS period_start
    FROM budgets bd CROSS JOIN today t
    LEFT JOIN selected_wallets sw ON sw.budget_id = bd.id
    WHERE bd.is_active = 1
),
cycles AS (
    SELECT b.*,
           CASE b.period
             WHEN 'weekly' THEN date(b.period_start, '+7 days')
             WHEN 'yearly' THEN date(b.period_start, '+1 year')
             ELSE date(b.period_start, '+1 month')
           END AS period_end_excl
    FROM b
),
''';

const String budgetRangeProgressSql =
    '''
$_budgetScopes
filter_wallets AS (SELECT value AS id FROM json_each(?)),
filter_categories AS (SELECT value AS id FROM json_each(?)),
r AS (
    SELECT bd.*, sw.wallet_ids, date(?) AS period_start, date(?) AS period_end_excl
    FROM budgets bd
    LEFT JOIN selected_wallets sw ON sw.budget_id = bd.id
    WHERE bd.is_active = 1 AND bd.period = ?
),
charges AS (
    SELECT * FROM transactions
    WHERE (NOT EXISTS (SELECT 1 FROM filter_wallets)
       OR wallet_id IN (SELECT id FROM filter_wallets))
      AND (NOT EXISTS (SELECT 1 FROM filter_categories)
       OR category_id IN (SELECT id FROM filter_categories))
),
$_budgetSpending
ORDER BY used_percent DESC
''';

const _budgetScopeMatch = r'''
AND (
  (r.wallet_ids IS NULL AND (r.wallet_id IS NULL OR tx.wallet_id = r.wallet_id))
  OR EXISTS (
    SELECT 1 FROM budget_wallets bw
    WHERE bw.budget_id = r.id AND bw.wallet_id = tx.wallet_id
  )
)
AND (r.category_id IS NULL OR tx.category_id IN
       (SELECT id FROM cat_tree WHERE root_id = r.category_id))
''';

const _budgetSpending =
    '''
s AS (
    SELECT r.*,
           COALESCE((
             SELECT SUM(tx.amount_minor)
             FROM charges tx
             JOIN wallets w ON w.id = tx.wallet_id
             WHERE tx.type = 'expense'
               AND w.currency = r.currency
               AND tx.occurred_at >= r.period_start
               AND tx.occurred_at <  r.period_end_excl
               $_budgetScopeMatch
           ), 0) AS spent_minor,
           CASE WHEN r.is_combined THEN (
             SELECT json_group_array(json_array(w.currency, tx.occurred_at, tx.amount_minor))
             FROM charges tx JOIN wallets w ON w.id = tx.wallet_id
             WHERE tx.type = 'expense' AND w.currency <> r.currency
               AND tx.occurred_at >= r.period_start
               AND tx.occurred_at < r.period_end_excl
               $_budgetScopeMatch
           ) END AS foreign_charges
    FROM r
)
SELECT  id AS budget_id, name, category_id, wallet_id, wallet_ids, currency, period,
        is_combined, alert_percent, foreign_charges,
        period_start, date(period_end_excl, '-1 day') AS period_end,
        amount_minor AS budget_minor, spent_minor,
        amount_minor - spent_minor AS remaining_minor,
        ROUND(100.0 * spent_minor / amount_minor, 1) AS used_percent,
        CASE WHEN spent_minor >  amount_minor THEN 'over'
             WHEN 100.0 * spent_minor / amount_minor >= alert_percent THEN 'warning'
             ELSE 'ok' END AS status
FROM s
''';
