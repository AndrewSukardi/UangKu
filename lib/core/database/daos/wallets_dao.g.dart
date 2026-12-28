// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wallets_dao.dart';

// ignore_for_file: type=lint
mixin _$WalletsDaoMixin on DatabaseAccessor<AppDatabase> {
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $BanksTable get banks => attachedDatabase.banks;
  $WalletsTable get wallets => attachedDatabase.wallets;
  $WalletReconciliationsTable get walletReconciliations =>
      attachedDatabase.walletReconciliations;
  $CategoriesTable get categories => attachedDatabase.categories;
  $PaymentPlansTable get paymentPlans => attachedDatabase.paymentPlans;
  $PlanPaymentsTable get planPayments => attachedDatabase.planPayments;
  $RecurringRulesTable get recurringRules => attachedDatabase.recurringRules;
  $TransactionsTable get transactions => attachedDatabase.transactions;
  WalletsDaoManager get managers => WalletsDaoManager(this);
}

class WalletsDaoManager {
  final _$WalletsDaoMixin _db;
  WalletsDaoManager(this._db);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db.attachedDatabase, _db.currencies);
  $$AppIconsTableTableManager get appIcons =>
      $$AppIconsTableTableManager(_db.attachedDatabase, _db.appIcons);
  $$BanksTableTableManager get banks =>
      $$BanksTableTableManager(_db.attachedDatabase, _db.banks);
  $$WalletsTableTableManager get wallets =>
      $$WalletsTableTableManager(_db.attachedDatabase, _db.wallets);
  $$WalletReconciliationsTableTableManager get walletReconciliations =>
      $$WalletReconciliationsTableTableManager(
        _db.attachedDatabase,
        _db.walletReconciliations,
      );
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$PaymentPlansTableTableManager get paymentPlans =>
      $$PaymentPlansTableTableManager(_db.attachedDatabase, _db.paymentPlans);
  $$PlanPaymentsTableTableManager get planPayments =>
      $$PlanPaymentsTableTableManager(_db.attachedDatabase, _db.planPayments);
  $$RecurringRulesTableTableManager get recurringRules =>
      $$RecurringRulesTableTableManager(
        _db.attachedDatabase,
        _db.recurringRules,
      );
  $$TransactionsTableTableManager get transactions =>
      $$TransactionsTableTableManager(_db.attachedDatabase, _db.transactions);
}
