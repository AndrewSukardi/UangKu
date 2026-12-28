// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'asset_purchases_dao.dart';

// ignore_for_file: type=lint
mixin _$AssetPurchasesDaoMixin on DatabaseAccessor<AppDatabase> {
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $CategoriesTable get categories => attachedDatabase.categories;
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $BanksTable get banks => attachedDatabase.banks;
  $WalletsTable get wallets => attachedDatabase.wallets;
  $PaymentPlansTable get paymentPlans => attachedDatabase.paymentPlans;
  $PlanPaymentsTable get planPayments => attachedDatabase.planPayments;
  $RecurringRulesTable get recurringRules => attachedDatabase.recurringRules;
  $TransactionsTable get transactions => attachedDatabase.transactions;
  $AssetPurchasesTable get assetPurchases => attachedDatabase.assetPurchases;
  AssetPurchasesDaoManager get managers => AssetPurchasesDaoManager(this);
}

class AssetPurchasesDaoManager {
  final _$AssetPurchasesDaoMixin _db;
  AssetPurchasesDaoManager(this._db);
  $$AppIconsTableTableManager get appIcons =>
      $$AppIconsTableTableManager(_db.attachedDatabase, _db.appIcons);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db.attachedDatabase, _db.currencies);
  $$BanksTableTableManager get banks =>
      $$BanksTableTableManager(_db.attachedDatabase, _db.banks);
  $$WalletsTableTableManager get wallets =>
      $$WalletsTableTableManager(_db.attachedDatabase, _db.wallets);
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
  $$AssetPurchasesTableTableManager get assetPurchases =>
      $$AssetPurchasesTableTableManager(
        _db.attachedDatabase,
        _db.assetPurchases,
      );
}
