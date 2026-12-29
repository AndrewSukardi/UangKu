// Drift table definitions. Table/column names map to snake_case SQL names
// (iconId -> icon_id), which the views/triggers in sql_objects.dart rely on.
import 'dart:math';

import 'package:UangKu/core/database/app_database.dart';
import 'package:drift/drift.dart';

import 'converters.dart';

String generateUuid() {
  final r = Random.secure();
  return List.generate(
    16,
    (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String nowUtcIso() =>
    '${DateTime.now().toUtc().toIso8601String().split('.').first}Z';

mixin HasUuid on Table {
  TextColumn get uuid => text().unique().clientDefault(generateUuid)();
}

mixin HasCreatedAt on Table {
  TextColumn get createdAt => text().clientDefault(nowUtcIso)();
}

// Kept in sync automatically by the *_touch triggers on every UPDATE.
mixin HasUpdatedAt on Table {
  TextColumn get updatedAt => text().clientDefault(nowUtcIso)();
}

// ---------------------------------------------------------------- currencies
@DataClassName('Currency')
class Currencies extends Table {
  TextColumn get code => text().withLength(min: 3, max: 3)();
  TextColumn get name => text()();
  TextColumn get symbol => text()();
  IntColumn get minorUnit =>
      integer().withDefault(const Constant(2))(); // IDR 0, USD 2
  TextColumn get zeroShortcut => text()
      .withDefault(const Constant('00'))
      .check(
        const CustomExpression<bool>("zero_shortcut IN ('0', '00', '000')"),
      )();

  @override
  Set<Column> get primaryKey => {code};
  @override
  bool get withoutRowId => true;
  @override
  List<String> get customConstraints => [
    'CHECK (code = upper(code))',
    'CHECK (minor_unit BETWEEN 0 AND 4)',
  ];
}

// Rates are entered in major units. Store the original decimal text losslessly.
class ExchangeRates extends Table {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('ratesFrom')
  TextColumn get source => text().references(Currencies, #code)();
  @ReferenceName('ratesTo')
  TextColumn get destination => text().references(Currencies, #code)();
  TextColumn get rate => text()();
  TextColumn get effectiveAt => text()();

  @override
  List<String> get customConstraints => ['CHECK (source <> destination)'];
}

// ------------------------------------------------------------ asset purchases
@DataClassName('AssetPurchase')
class AssetPurchases extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get description => text().nullable()();
  // The linked expense is the source of truth for the funding wallet.
  IntColumn get transactionId => integer().nullable().references(
    Transactions,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get currency => text().references(Currencies, #code)();
  IntColumn get amountMinor => integer()();
  TextColumn get purchasedOn => text()(); // 'YYYY-MM-DD' in local time

  @override
  List<String> get customConstraints => [
    'CHECK (length(trim(name)) BETWEEN 1 AND 80)',
    'CHECK (amount_minor > 0)',
    "CHECK (date(purchased_on, '+0 days') IS purchased_on)",
  ];
}

// --------------------------------------------------------------------- icons
// Named AppIcons (not Icons) so it never clashes with Flutter's Icons class.
@DataClassName('AppIcon')
class AppIcons extends Table with HasCreatedAt {
  @override
  String get tableName => 'icons';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind =>
      text().map(const IconKindConverter())(); // asset | custom
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get value =>
      text().nullable()(); // asset: file name e.g. 'credit-card.png'
  BlobColumn get image =>
      blob().nullable()(); // custom only: PNG/JPEG/WEBP bytes (max 256 KB)
  TextColumn get mimeType => text().nullable()();
  TextColumn get tags => text().nullable()();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();

  @override
  List<String> get customConstraints => [
    "CHECK ((kind = 'asset' AND value IS NOT NULL AND image IS NULL) "
        "OR (kind = 'custom' AND image IS NOT NULL AND mime_type IS NOT NULL AND length(image) <= 262144))",
    "CHECK (mime_type IS NULL OR mime_type IN ('image/png','image/jpeg','image/webp'))",
  ];
}

// --------------------------------------------------------------------- banks
// Issuer of a bank account / debit card / credit card. Logo is an SVG:
//   logoAsset = source logo file name ('bca.svg')              (built-in banks)
//   logoSvg   = SVG markup supplied by the user                 (custom banks, <= 200 KB)
@DataClassName('Bank')
class Banks extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get code =>
      text().nullable().unique()(); // 'bca'; null for custom banks
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type =>
      text().map(const BankTypeConverter())(); // bank | digital_bank | ewallet
  TextColumn get shortName => text().nullable()();
  TextColumn get logoAsset => text().nullable()();
  TextColumn get logoSvg => text().nullable()();
  // Custom bank without an SVG: an icon (IconAssets PNG / uploaded) shown on a badge of `color`.
  IntColumn get iconId => integer().nullable().references(
    AppIcons,
    #id,
    onDelete: KeyAction.setNull,
  )();
  // Brand colour '#RRGGBB'. Wallets linked to this bank follow it unless they set their own.
  TextColumn get color => text().nullable()();
  TextColumn get country => text().withDefault(const Constant('ID'))();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    'CHECK ((logo_asset IS NOT NULL) + (logo_svg IS NOT NULL) + (icon_id IS NOT NULL) <= 1)',
    "CHECK (color IS NULL OR color GLOB '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]')",
    "CHECK (logo_svg IS NULL OR (length(logo_svg) <= 204800 AND instr(lower(logo_svg), '<svg') > 0))",
  ];
}

// ------------------------------------------------------------------- wallets
@DataClassName('Wallet')
class Wallets extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type => text().map(const WalletTypeConverter())();
  TextColumn get currency => text().references(Currencies, #code)();
  IntColumn get iconId => integer().nullable().references(
    AppIcons,
    #id,
    onDelete: KeyAction.setNull,
  )();
  // Bank account / debit card / credit card issuer (optional for cash, e-wallet...).
  IntColumn get bankId => integer().nullable().references(
    Banks,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get color => text().nullable()(); // '#RRGGBB'
  IntColumn get initialBalanceMinor =>
      integer().withDefault(const Constant(0))();
  BoolColumn get isEmergency => boolean().withDefault(const Constant(false))();
  BoolColumn get includeInTotal =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();
  IntColumn get creditLimitMinor => integer().nullable()();
  IntColumn get statementDay =>
      integer().nullable()(); // cycle cut-off, 1..31 (clamped to month end)
  IntColumn get releaseDay =>
      integer().nullable()(); // statement issued; null = statementDay
  IntColumn get dueDay => integer().nullable()(); // payment deadline

  @override
  List<String> get customConstraints => [
    "CHECK (color IS NULL OR color GLOB '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]')",
    'CHECK (statement_day IS NULL OR statement_day BETWEEN 1 AND 31)',
    'CHECK (release_day IS NULL OR release_day IS NULL OR release_day BETWEEN 1 AND 31)',
    'CHECK (due_day IS NULL OR due_day BETWEEN 1 AND 31)',
  ];
}

@DataClassName('WalletReconciliation')
class WalletReconciliations extends Table with HasCreatedAt {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.cascade)();
  IntColumn get balanceBeforeMinor => integer()();
  IntColumn get balanceAfterMinor => integer()();
}

// ---------------------------------------------------------------- categories
@DataClassName('Category')
class Categories extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get parentId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type => text().map(const CategoryTypeConverter())();
  IntColumn get iconId => integer().nullable().references(
    AppIcons,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get color => text().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    "CHECK (color IS NULL OR color GLOB '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]')",
    'CHECK (parent_id IS NULL OR parent_id <> id)',
  ];
}

// -------------------------------------------------------------- transactions
// transfer = ONE row (wallet_id -> to_wallet_id). Money is always minor units.
@DataClassName('TransactionEntry')
class Transactions extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text().map(const TxTypeConverter())();
  // Two FKs point to Wallets, so each needs its own @ReferenceName (Drift requirement).
  @ReferenceName('transactions')
  IntColumn get walletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.restrict,
  )();
  @ReferenceName('incomingTransfers')
  IntColumn get toWalletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get amountMinor => integer()();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  IntColumn get toAmountMinor =>
      integer().nullable()(); // cross-currency transfers
  // Set when this transaction is a loan disbursement / repayment (see Loans).
  // Money that belongs to a plan. planId alone = disbursement (loan money in/out),
  // planId + planPaymentId = a payment of one monthly row.
  IntColumn get planId => integer().nullable().references(
    PaymentPlans,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get planPaymentId => integer().nullable().references(
    PlanPayments,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get recurringRuleId => integer().nullable().references(
    RecurringRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get occurredAt => text()(); // use toDbLocal(DateTime)
  TextColumn get note => text().nullable()();
  TextColumn get description => text().nullable()();

  @override
  List<String> get customConstraints => [
    'CHECK (amount_minor > 0)',
    'CHECK (to_amount_minor IS NULL OR to_amount_minor > 0)',
    "CHECK (occurred_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*')",
    "CHECK ((type = 'transfer' AND to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id AND category_id IS NULL) "
        "OR (type IN ('income','expense') AND to_wallet_id IS NULL AND to_amount_minor IS NULL))",
    'CHECK (wallet_id IS NOT NULL OR plan_id IS NOT NULL)',
    'CHECK (plan_payment_id IS NULL OR plan_id IS NOT NULL)',
    "CHECK (plan_id IS NULL OR type <> 'transfer')",
  ];
}

// Keep images out of transaction history and aggregate queries.
class TransactionPhotos extends Table {
  IntColumn get transactionId =>
      integer().references(Transactions, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  BlobColumn get jpeg => blob()();

  @override
  Set<Column> get primaryKey => {transactionId, position};

  @override
  List<String> get customConstraints => [
    'CHECK (position >= 0)',
    'CHECK (length(jpeg) BETWEEN 1 AND 196608)',
  ];
}

// ---------------------------------------------------------- recurring rules
// A rule is only a template. When it fires, a real row is inserted into
// transactions (see TransactionsDao.postDueRecurring).
@DataClassName('RecurringRule')
class RecurringRules extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text().map(const TxTypeConverter())();
  @ReferenceName('recurringRules')
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.cascade)();

  @ReferenceName('incomingRecurringRules')
  IntColumn get toWalletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get amountMinor => integer()();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  IntColumn get toAmountMinor =>
      integer().nullable().customConstraint('CHECK (to_amount_minor > 0)')();
  TextColumn get note => text().nullable()();
  TextColumn get description => text().nullable()();

  TextColumn get frequency =>
      text()(); // daily | weekly | monthly | yearly | custom
  IntColumn get intervalCount => integer().withDefault(const Constant(1))();
  TextColumn get startDate => text()(); // 'YYYY-MM-DD'
  TextColumn get endDate => text().nullable()();
  TextColumn get nextDueDate => text()(); // next date to post
  TextColumn get timeOfDay =>
      text().withDefault(const Constant('09:00'))(); // 'HH:MM'
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => [
    'CHECK (amount_minor > 0)',
    'CHECK (fee_minor >= 0)',
    'CHECK (interval_count >= 1)',
    "CHECK (frequency IN ('daily','weekly','monthly','yearly','custom'))",
    "CHECK (time_of_day GLOB '[0-2][0-9]:[0-5][0-9]')",
    "CHECK ((type = 'transfer' AND to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id AND category_id IS NULL) "
        "OR (type IN ('income','expense') AND to_wallet_id IS NULL))",
  ];
}

// Only used when frequency = 'custom' (for example 15 Dec and 16 Dec).
@DataClassName('RecurringRuleDate')
class RecurringRuleDates extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ruleId =>
      integer().references(RecurringRules, #id, onDelete: KeyAction.cascade)();
  TextColumn get dueDate => text()(); // 'YYYY-MM-DD'
  BoolColumn get isPosted => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {ruleId, dueDate},
  ];
}

// ---------------------------------------------------------------- bookmarks
// A saved transaction template. Everything except the date is reused.
@DataClassName('TxBookmark')
class TxBookmarks extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type => text().map(const TxTypeConverter())();

  @ReferenceName('bookmarks')
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.cascade)();
  @ReferenceName('incomingBookmarks')
  IntColumn get toWalletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();

  IntColumn get amountMinor => integer()();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get installmentJson => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => [
    'CHECK (amount_minor > 0)',
    'CHECK (fee_minor >= 0)',
    "CHECK ((type = 'transfer' AND to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id AND category_id IS NULL) "
        "OR (type IN ('income','expense') AND to_wallet_id IS NULL))",
  ];
}

// ------------------------------------------------------------------- budgets
// categoryId null = overall budget. walletId stores legacy single-wallet scopes.
@DataClassName('Budget')
class Budgets extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  BoolColumn get isCombined => boolean().withDefault(const Constant(false))();
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get walletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get currency => text().references(Currencies, #code)();
  IntColumn get amountMinor => integer()();
  TextColumn get period => text().map(const BudgetPeriodConverter())();
  IntColumn get startDay => integer().withDefault(const Constant(1))(); // 1..28
  IntColumn get alertPercent => integer().withDefault(const Constant(80))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => [
    'CHECK (amount_minor > 0)',
    'CHECK (start_day BETWEEN 1 AND 28)',
    'CHECK (alert_percent BETWEEN 1 AND 100)',
  ];
}

@DataClassName('BudgetWallet')
class BudgetWallets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get budgetId =>
      integer().references(Budgets, #id, onDelete: KeyAction.cascade)();

  // Retain the scope if a wallet is deleted, even when it was the last one.
  IntColumn get walletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.setNull,
  )();

  @override
  List<Set<Column>> get uniqueKeys => [
    {budgetId, walletId},
  ];
}

@DataClassName('CardStatement')
class CardStatements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.cascade)();
  TextColumn get statementDate => text()(); // 'YYYY-MM-DD'
  TextColumn get releaseDate => text().nullable()();
  TextColumn get dueDate => text()();
  IntColumn get totalDueMinor => integer().nullable()();
  IntColumn get minDueMinor => integer().nullable()();
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  TextColumn get paidAt => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {walletId, dueDate},
  ];
}

@DataClassName('CardReminder')
class CardReminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get walletId =>
      integer().references(Wallets, #id, onDelete: KeyAction.cascade)();
  TextColumn get event => text().map(const CardEventConverter())();
  IntColumn get daysBefore => integer().withDefault(const Constant(0))();
  TextColumn get remindTime =>
      text().withDefault(const Constant('09:00'))(); // 'HH:MM'
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  TextColumn get lastNotifiedEvent =>
      text().nullable()(); // event date already notified

  @override
  List<Set<Column>> get uniqueKeys => [
    {walletId, event, daysBefore},
  ];
  @override
  List<String> get customConstraints => [
    'CHECK (days_before BETWEEN 0 AND 30)',
    "CHECK (remind_time GLOB '[0-2][0-9]:[0-5][0-9]')",
  ];
}

@DataClassName('PaymentPlan')
class PaymentPlans extends Table with HasUuid, HasCreatedAt, HasUpdatedAt {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get kind => text().map(const PlanKindConverter())();
  // cardInstallment: the credit card wallet. loan: default wallet (optional).
  IntColumn get walletId => integer().nullable().references(
    Wallets,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get categoryId => integer().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get counterparty => text().nullable()(); // loan only
  TextColumn get currency => text().references(Currencies, #code)();
  IntColumn get principalMinor => integer()();
  IntColumn get interestRateBp =>
      integer().withDefault(const Constant(0))(); // 5% = 500 (info only)
  IntColumn get adminFeeMinor => integer().withDefault(const Constant(0))();
  IntColumn get termMonths => integer()();
  TextColumn get startDate => text()(); // 'YYYY-MM-DD' (purchase / loan date)
  BoolColumn get isCancelled => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();

  @override
  List<String> get customConstraints => [
    'CHECK (principal_minor > 0)',
    'CHECK (interest_rate_bp >= 0)',
    'CHECK (admin_fee_minor >= 0)',
    'CHECK (term_months BETWEEN 1 AND 600)',
    "CHECK (kind <> 'card_installment' OR wallet_id IS NOT NULL)",
  ];
}

@DataClassName('PlanPayment')
class PlanPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get planId =>
      integer().references(PaymentPlans, #id, onDelete: KeyAction.cascade)();
  IntColumn get seq => integer()(); // 1..term
  TextColumn get dueDate => text()(); // 'YYYY-MM-DD'
  IntColumn get principalMinor => integer()();
  IntColumn get interestMinor => integer().withDefault(const Constant(0))();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  IntColumn get totalMinor => integer()(); // = principal + interest + fee
  BoolColumn get skipAutomaticPosting =>
      boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {planId, seq},
  ];
  @override
  List<String> get customConstraints => [
    'CHECK (seq >= 1)',
    'CHECK (principal_minor >= 0)',
    'CHECK (interest_minor >= 0)',
    'CHECK (fee_minor >= 0)',
    'CHECK (total_minor > 0)',
    'CHECK (total_minor = principal_minor + interest_minor + fee_minor)',
  ];
}
