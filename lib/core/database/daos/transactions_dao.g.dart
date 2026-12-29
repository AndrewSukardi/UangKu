// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'transactions_dao.dart';

// ignore_for_file: type=lint
mixin _$TransactionsDaoMixin on DatabaseAccessor<AppDatabase> {
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $BanksTable get banks => attachedDatabase.banks;
  $WalletsTable get wallets => attachedDatabase.wallets;
  $CategoriesTable get categories => attachedDatabase.categories;
  $PaymentPlansTable get paymentPlans => attachedDatabase.paymentPlans;
  $PlanPaymentsTable get planPayments => attachedDatabase.planPayments;
  $RecurringRulesTable get recurringRules => attachedDatabase.recurringRules;
  $TransactionsTable get transactions => attachedDatabase.transactions;
  $TransactionPhotosTable get transactionPhotos =>
      attachedDatabase.transactionPhotos;
  $RecurringRuleDatesTable get recurringRuleDates =>
      attachedDatabase.recurringRuleDates;
  $TxBookmarksTable get txBookmarks => attachedDatabase.txBookmarks;
  TransactionsDaoManager get managers => TransactionsDaoManager(this);
}

class TransactionsDaoManager {
  final _$TransactionsDaoMixin _db;
  TransactionsDaoManager(this._db);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db.attachedDatabase, _db.currencies);
  $$AppIconsTableTableManager get appIcons =>
      $$AppIconsTableTableManager(_db.attachedDatabase, _db.appIcons);
  $$BanksTableTableManager get banks =>
      $$BanksTableTableManager(_db.attachedDatabase, _db.banks);
  $$WalletsTableTableManager get wallets =>
      $$WalletsTableTableManager(_db.attachedDatabase, _db.wallets);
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
  $$TransactionPhotosTableTableManager get transactionPhotos =>
      $$TransactionPhotosTableTableManager(
        _db.attachedDatabase,
        _db.transactionPhotos,
      );
  $$RecurringRuleDatesTableTableManager get recurringRuleDates =>
      $$RecurringRuleDatesTableTableManager(
        _db.attachedDatabase,
        _db.recurringRuleDates,
      );
  $$TxBookmarksTableTableManager get txBookmarks =>
      $$TxBookmarksTableTableManager(_db.attachedDatabase, _db.txBookmarks);
}
