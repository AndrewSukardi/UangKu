// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'credit_cards_dao.dart';

// ignore_for_file: type=lint
mixin _$CreditCardsDaoMixin on DatabaseAccessor<AppDatabase> {
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $AppIconsTable get appIcons => attachedDatabase.appIcons;
  $BanksTable get banks => attachedDatabase.banks;
  $WalletsTable get wallets => attachedDatabase.wallets;
  $CategoriesTable get categories => attachedDatabase.categories;
  $PaymentPlansTable get paymentPlans => attachedDatabase.paymentPlans;
  $PlanPaymentsTable get planPayments => attachedDatabase.planPayments;
  $RecurringRulesTable get recurringRules => attachedDatabase.recurringRules;
  $TransactionsTable get transactions => attachedDatabase.transactions;
  $CardStatementsTable get cardStatements => attachedDatabase.cardStatements;
  $CardRemindersTable get cardReminders => attachedDatabase.cardReminders;
  CreditCardsDaoManager get managers => CreditCardsDaoManager(this);
}

class CreditCardsDaoManager {
  final _$CreditCardsDaoMixin _db;
  CreditCardsDaoManager(this._db);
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
  $$CardStatementsTableTableManager get cardStatements =>
      $$CardStatementsTableTableManager(
        _db.attachedDatabase,
        _db.cardStatements,
      );
  $$CardRemindersTableTableManager get cardReminders =>
      $$CardRemindersTableTableManager(_db.attachedDatabase, _db.cardReminders);
}
