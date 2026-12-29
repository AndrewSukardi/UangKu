import 'category_defaults_v2.dart';

/// Append one group of SQL statements per schema change, oldest first.
/// For example, the first group upgrades v1 to v2 on devices AND in backups.
/// Keep released groups immutable. See docs/google-drive-backups.md.
const appMigrations = SchemaMigrations([
  categoryDefaultsV2,
  [
    '''CREATE TABLE transaction_photos (
      transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      jpeg BLOB NOT NULL,
      PRIMARY KEY (transaction_id),
      CHECK (length(jpeg) BETWEEN 1 AND 196608)
    )''',
  ],
  [
    'ALTER TABLE transaction_photos RENAME TO single_transaction_photos',
    '''CREATE TABLE transaction_photos (
      transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      position INTEGER NOT NULL,
      jpeg BLOB NOT NULL,
      PRIMARY KEY (transaction_id, position),
      CHECK (position >= 0),
      CHECK (length(jpeg) BETWEEN 1 AND 196608)
    )''',
    '''INSERT INTO transaction_photos (transaction_id, position, jpeg)
       SELECT transaction_id, 0, jpeg FROM single_transaction_photos''',
    'DROP TABLE single_transaction_photos',
  ],
  // Loan entries may track a balance without touching a wallet.
  [
    '''CREATE TABLE transactions_v5 ("uuid" TEXT NOT NULL UNIQUE,
  "created_at" TEXT NOT NULL,
  "updated_at" TEXT NOT NULL,
  "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  "type" TEXT NOT NULL,
  "wallet_id" INTEGER NULL REFERENCES wallets (id) ON DELETE RESTRICT,
  "to_wallet_id" INTEGER NULL REFERENCES wallets (id) ON DELETE RESTRICT,
  "category_id" INTEGER NULL REFERENCES categories (id) ON DELETE SET NULL,
  "amount_minor" INTEGER NOT NULL,
  "fee_minor" INTEGER NOT NULL DEFAULT 0,
  "to_amount_minor" INTEGER NULL,
  "plan_id" INTEGER NULL REFERENCES payment_plans (id) ON DELETE SET NULL,
  "plan_payment_id" INTEGER NULL REFERENCES plan_payments (id) ON DELETE SET NULL,
  "recurring_rule_id" INTEGER NULL REFERENCES recurring_rules (id) ON DELETE SET NULL,
  "occurred_at" TEXT NOT NULL,
  "note" TEXT NULL,
  "description" TEXT NULL,
  CHECK (amount_minor > 0),
  CHECK (to_amount_minor IS NULL OR to_amount_minor > 0),
  CHECK (occurred_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*'),
  CHECK ((type = 'transfer' AND to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id AND category_id IS NULL) OR (type IN ('income','expense') AND to_wallet_id IS NULL AND to_amount_minor IS NULL)),
  CHECK (wallet_id IS NOT NULL OR plan_id IS NOT NULL),
  CHECK (plan_payment_id IS NULL OR plan_id IS NOT NULL),
  CHECK (plan_id IS NULL OR type <> 'transfer'))''',
    '''INSERT INTO transactions_v5 (
          uuid, created_at, updated_at, id, type, wallet_id, to_wallet_id, category_id, amount_minor,
          fee_minor, to_amount_minor, plan_id, plan_payment_id, recurring_rule_id,
           occurred_at, note, description)
       SELECT uuid, created_at, updated_at, id, type, wallet_id, to_wallet_id, category_id, amount_minor,
          fee_minor, to_amount_minor, plan_id, plan_payment_id, recurring_rule_id,
           occurred_at, note, description
       FROM transactions''',
    '''UPDATE sqlite_sequence SET seq = max(seq, COALESCE(
         (SELECT seq FROM sqlite_sequence WHERE name = 'transactions'), 0))
       WHERE name = 'transactions_v5' ''',
    'DROP TABLE transactions',
    'ALTER TABLE transactions_v5 RENAME TO transactions',
  ],
]);

class SchemaMigrations {
  const SchemaMigrations(this.steps);

  final List<List<String>> steps;
  int get version => steps.length + 1;

  Iterable<String> between(int from, int to) {
    if (from < 1 || from > to || to > version) {
      throw const FormatException('Unsupported database version');
    }
    return steps.getRange(from - 1, to - 1).expand((step) => step);
  }
}
