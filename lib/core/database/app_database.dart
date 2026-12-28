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

  // Development builds start with a fresh database after schema changes.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      for (final statement in schemaSql) {
        await customStatement(statement);
      }
      await seedDefaults(this);
    },
    beforeOpen: (_) async {
      // SQLite enforces foreign keys per connection.
      await customStatement('PRAGMA foreign_keys = ON');
      await iconsDao.syncBuiltinIcons();
      await banksDao.syncBuiltinBanks();
    },
  );
}
