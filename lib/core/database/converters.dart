// Enums + converters. Each enum is stored in SQLite as snake_case text,
// e.g. WalletType.creditCard  <->  'credit_card'  (matches the CHECK constraints).
import 'package:drift/drift.dart';

enum WalletType { cash, bank, ewallet, savings, investment, creditCard, other }

enum CategoryType { income, expense, other, asset }

enum TxType { income, expense, transfer }

enum BudgetPeriod { weekly, monthly, yearly }

/// asset  = bundled PNG (value = file name from IconAssets)
/// custom = image uploaded by the user (stored as BLOB)
enum IconKind { asset, custom }

enum CardEvent { statement, release, due }

/// flatTotal: rate x principal once | flatYearly: rate x principal x years
/// flatMonthly: rate x principal x months | reducingYearly: annual rate on remaining balance
enum InterestBasis { flatTotal, flatYearly, flatMonthly, reducingYearly }

enum InstallmentStatus { active, completed, cancelled }

/// debt = hutang (you owe) | receivable = piutang (someone owes you)
/// Credit-card purchases on instalment live in CardInstallments, not here.
enum LoanType { debt, receivable }

enum LoanStatus { active, paidOff, defaulted, cancelled }

/// bank = conventional bank | digitalBank = digital-only bank (Jago, SeaBank...) |
/// ewallet = e-wallet provider (GoPay, OVO, DANA...)
enum BankType { bank, digitalBank, ewallet, emoney }

enum PlanKind {
  debt('debt'), // hutang: you owe. disbursement = income, payment = expense
  receivable('receivable'), // piutang: others owe you. disbursement = expense, payment = income
  cardInstallment('card_installment'); // purchase split on a credit card. payment = expense on the card
 
  const PlanKind(this.sql);
  final String sql;
}

extension WalletTypeBankRules on WalletType {
  /// Which kinds of bank/provider can be linked to this wallet type (the database enforces
  /// the same rule). null = no restriction. Use it to filter the bank picker.
  List<BankType>? get allowedBankTypes => switch (this) {
        WalletType.ewallet => [BankType.ewallet],
        WalletType.bank ||
        WalletType.savings ||
        WalletType.creditCard =>
          [BankType.bank, BankType.digitalBank],
        _ => null,
      };
}

String _snake(String s) =>
    s.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

// Each converter extends TypeConverter<Enum, String> DIRECTLY (no generic base class),
// because drift_dev's analyzer reads the two type arguments straight from the class.
// Stored value = snake_case of the enum name: WalletType.creditCard <-> 'credit_card'.
T _decodeEnum<T extends Enum>(List<T> values, String fromDb) =>
    values.firstWhere((e) => _snake(e.name) == fromDb);

class WalletTypeConverter extends TypeConverter<WalletType, String> {
  const WalletTypeConverter();

  @override
  WalletType fromSql(String fromDb) => _decodeEnum(WalletType.values, fromDb);

  @override
  String toSql(WalletType value) => _snake(value.name);
}

class CategoryTypeConverter extends TypeConverter<CategoryType, String> {
  const CategoryTypeConverter();

  @override
  CategoryType fromSql(String fromDb) => _decodeEnum(CategoryType.values, fromDb);

  @override
  String toSql(CategoryType value) => _snake(value.name);
}

class TxTypeConverter extends TypeConverter<TxType, String> {
  const TxTypeConverter();

  @override
  TxType fromSql(String fromDb) => _decodeEnum(TxType.values, fromDb);

  @override
  String toSql(TxType value) => _snake(value.name);
}

class RecurFreq {
  static const daily = 'daily';
  static const weekly = 'weekly';
  static const monthly = 'monthly';
  static const yearly = 'yearly';
  static const custom = 'custom';
}

class BudgetPeriodConverter extends TypeConverter<BudgetPeriod, String> {
  const BudgetPeriodConverter();

  @override
  BudgetPeriod fromSql(String fromDb) => _decodeEnum(BudgetPeriod.values, fromDb);

  @override
  String toSql(BudgetPeriod value) => _snake(value.name);
}

class IconKindConverter extends TypeConverter<IconKind, String> {
  const IconKindConverter();

  @override
  IconKind fromSql(String fromDb) => _decodeEnum(IconKind.values, fromDb);

  @override
  String toSql(IconKind value) => _snake(value.name);
}

class CardEventConverter extends TypeConverter<CardEvent, String> {
  const CardEventConverter();

  @override
  CardEvent fromSql(String fromDb) => _decodeEnum(CardEvent.values, fromDb);

  @override
  String toSql(CardEvent value) => _snake(value.name);
}

class InterestBasisConverter extends TypeConverter<InterestBasis, String> {
  const InterestBasisConverter();

  @override
  InterestBasis fromSql(String fromDb) => _decodeEnum(InterestBasis.values, fromDb);

  @override
  String toSql(InterestBasis value) => _snake(value.name);
}

class InstallmentStatusConverter extends TypeConverter<InstallmentStatus, String> {
  const InstallmentStatusConverter();

  @override
  InstallmentStatus fromSql(String fromDb) => _decodeEnum(InstallmentStatus.values, fromDb);

  @override
  String toSql(InstallmentStatus value) => _snake(value.name);
}

class LoanTypeConverter extends TypeConverter<LoanType, String> {
  const LoanTypeConverter();

  @override
  LoanType fromSql(String fromDb) => _decodeEnum(LoanType.values, fromDb);

  @override
  String toSql(LoanType value) => _snake(value.name);
}

class BankTypeConverter extends TypeConverter<BankType, String> {
  const BankTypeConverter();

  @override
  BankType fromSql(String fromDb) => _decodeEnum(BankType.values, fromDb);

  @override
  String toSql(BankType value) => _snake(value.name);
}

class LoanStatusConverter extends TypeConverter<LoanStatus, String> {
  const LoanStatusConverter();

  @override
  LoanStatus fromSql(String fromDb) => _decodeEnum(LoanStatus.values, fromDb);

  @override
  String toSql(LoanStatus value) => _snake(value.name);
}

/// occurred_at is stored as LOCAL wall-clock text 'YYYY-MM-DD HH:MM:SS'
/// so SQL date()/budget-period logic matches what the user sees.
String toDbLocal(DateTime d) {
  final l = d.toLocal();
  String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
  return '${p(l.year, 4)}-${p(l.month)}-${p(l.day)} ${p(l.hour)}:${p(l.minute)}:${p(l.second)}';
}

DateTime fromDbLocal(String s) => DateTime.parse(s); // no offset -> local time


class PlanKindConverter extends TypeConverter<PlanKind, String> {
  const PlanKindConverter();
  @override
  PlanKind fromSql(String fromDb) => PlanKind.values.firstWhere((k) => k.sql == fromDb);
  @override
  String toSql(PlanKind value) => value.sql;
}
