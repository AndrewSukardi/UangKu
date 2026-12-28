// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'budgets_dao.dart';

// ignore_for_file: type=lint
mixin _$BudgetsDaoMixin on DatabaseAccessor<AppDatabase> {
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $CategoriesTable get categories => attachedDatabase.categories;
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $BanksTable get banks => attachedDatabase.banks;
  $WalletsTable get wallets => attachedDatabase.wallets;
  $BudgetsTable get budgets => attachedDatabase.budgets;
  $BudgetWalletsTable get budgetWallets => attachedDatabase.budgetWallets;
  $PaymentPlansTable get paymentPlans => attachedDatabase.paymentPlans;
  $PlanPaymentsTable get planPayments => attachedDatabase.planPayments;
  $RecurringRulesTable get recurringRules => attachedDatabase.recurringRules;
  $TransactionsTable get transactions => attachedDatabase.transactions;
  BudgetsDaoManager get managers => BudgetsDaoManager(this);
}

class BudgetsDaoManager {
  final _$BudgetsDaoMixin _db;
  BudgetsDaoManager(this._db);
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
  $$BudgetsTableTableManager get budgets =>
      $$BudgetsTableTableManager(_db.attachedDatabase, _db.budgets);
  $$BudgetWalletsTableTableManager get budgetWallets =>
      $$BudgetWalletsTableTableManager(_db.attachedDatabase, _db.budgetWallets);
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
