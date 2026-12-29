import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'converters.dart';
import 'daos/asset_purchases_dao.dart';
import 'daos/banks_dao.dart';
import 'daos/budgets_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/credit_cards_dao.dart';
import 'daos/icons_dao.dart';
import 'daos/plans_dao.dart';
import 'daos/transactions_dao.dart';
import 'daos/wallets_dao.dart';
import 'schema_migrations.dart';
import 'seed.dart';
import 'sql_objects.dart';
import 'tables.dart';

export 'package:UangKu/core/assets/banks.dart';
export 'package:UangKu/core/assets/icons.dart';

export 'converters.dart';
export 'exchange_rates.dart' show CurrencyShortcuts;
export 'installment_calculator.dart';
export 'models.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Currencies,
    ExchangeRates,
    AssetPurchases,
    AppIcons,
    Banks,
    Wallets,
    WalletReconciliations,
    Categories,
    Transactions,
    TransactionPhotos,
    Budgets,
    BudgetWallets,
    CardStatements,
    CardReminders,
    PaymentPlans,
    PlanPayments,
    RecurringRules,
    RecurringRuleDates,
    TxBookmarks,
  ],
  daos: [
    AssetPurchasesDao,
    IconsDao,
    BanksDao,
    WalletsDao,
    CategoriesDao,
    TransactionsDao,
    BudgetsDao,
    PlansDao,
    CreditCardsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Tests can supply an in-memory or temporary database.
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'money_tracker'));

  SchemaMigrations get migrations => appMigrations;

  @override
  int get schemaVersion => migrations.version;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      for (final statement in schemaSql) {
        await customStatement(statement);
      }
      await seedDefaults(this);
    },
    onUpgrade: (_, from, to) async {
      final statements = migrations.between(from, to);
      // Rebuilding a parent table must not cascade deletes into its children.
      await customStatement('PRAGMA foreign_keys = OFF');
      await transaction(() async {
        // schemaSql owns these objects. Rebuild them against the final layout
        // so obsolete views and touch triggers never run during a conversion.
        final objects = await customSelect("""
          SELECT type, name FROM sqlite_master
          WHERE (type = 'view' AND name GLOB 'v_*')
             OR (type = 'trigger' AND name GLOB 'trg_*')
             OR (type = 'index' AND (name GLOB 'ix_*' OR name GLOB 'ux_*'))
        """).get();
        for (final object in objects) {
          final name = object.read<String>('name').replaceAll('"', '""');
          await customStatement('DROP ${object.read<String>('type')} "$name"');
        }
        for (final sql in statements.followedBy(schemaSql)) {
          await customStatement(sql);
        }
        for (final table in allTables) {
          final fields = await customSelect(
            'SELECT name FROM pragma_table_info(?)',
            variables: [Variable.withString(table.actualTableName)],
          ).get();
          final names = fields.map((row) => row.read<String>('name')).toSet();
          if (names.length != table.$columns.length ||
              !table.$columns.every((column) => names.contains(column.name))) {
            throw StateError(
              'Incomplete migration for ${table.actualTableName}',
            );
          }
        }
        if ((await customSelect('PRAGMA foreign_key_check').get()).isNotEmpty) {
          throw StateError('Migration left invalid references');
        }
        // Commit the version with the changes, even if startup is interrupted
        // before Drift finishes its beforeOpen callbacks.
        await customStatement('PRAGMA user_version = $to');
      });
    },
    beforeOpen: (_) async {
      // SQLite enforces foreign keys per connection.
      await customStatement('PRAGMA foreign_keys = ON');
      await iconsDao.syncBuiltinIcons();
      await banksDao.syncBuiltinBanks();
    },
  );
}
