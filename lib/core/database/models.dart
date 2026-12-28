// Plain read-models returned by the DAOs (joins + SQL views).
import 'app_database.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;

// ------------------------------------------------------------ wallets / categories
/// A history event only. The wallet balance already includes this amount.
class WalletOpening {
  const WalletOpening._(this.wallet, this.amountMinor, this.time);

  final Wallet wallet;
  final int amountMinor;
  final DateTime time;

  static WalletOpening? from(
    Wallet wallet,
    Iterable<WalletReconciliation> adjustments,
  ) {
    // Reconciliation changes the stored opening by the observed difference.
    // Reverse those changes, including adjustments made before this feature.
    var amount = BigInt.from(wallet.initialBalanceMinor);
    for (final entry in adjustments) {
      amount +=
          BigInt.from(entry.balanceBeforeMinor) -
          BigInt.from(entry.balanceAfterMinor);
    }
    if (amount == BigInt.zero) return null;
    return WalletOpening._(
      wallet,
      amount.toInt(),
      DateTime.parse(wallet.createdAt).toLocal(),
    );
  }
}

class WalletBalance {
  final int walletId;
  final String name, currency;
  final WalletType type;
  final int? iconId;
  final String? color;
  final int balanceMinor;
  final int? statementDay, dueDay, statementBalanceMinor;
  final DateTime? statementDate, dueDate;
  final int reservedMinor;
  final bool isEmergency;
  const WalletBalance({
    required this.walletId,
    required this.name,
    required this.currency,
    required this.type,
    required this.balanceMinor,
    this.statementDay,
    this.dueDay,
    this.statementDate,
    this.dueDate,
    this.statementBalanceMinor,
    this.reservedMinor = 0,
    this.isEmergency = false,
    this.iconId,
    this.color,
  });

  int get usedCreditMinor => type == WalletType.creditCard
      ? CreditCardSummary.usedFromBalance(balanceMinor - reservedMinor)
      : 0;

  int get paymentDueMinor => type == WalletType.creditCard
      ? CreditCardSummary.usedFromBalance(statementBalanceMinor ?? balanceMinor)
      : 0;
}

class WalletWithIcon {
  final Wallet wallet;
  final AppIcon? icon;
  final Bank? bank; // issuer, if the wallet is linked to a bank
  final AppIcon? bankIcon; // the bank's icon (custom banks without an SVG)
  const WalletWithIcon(this.wallet, this.icon, [this.bank, this.bankIcon]);

  /// The wallet's own colour if the user set one, otherwise the bank's brand colour.
  /// '#RRGGBB' or null (convert with colorFromHex in widgets/hex_color.dart).
  String? get displayColor => wallet.color ?? bank?.color;
}

@immutable
class WalletFilter {
  const WalletFilter({
    this.includeArchived = false,
    this.excludeTypes = const [],
  });

  final bool includeArchived;
  final List<String> excludeTypes;

  @override
  bool operator ==(Object other) =>
      other is WalletFilter &&
      other.includeArchived == includeArchived &&
      listEquals(other.excludeTypes, excludeTypes);

  @override
  int get hashCode =>
      Object.hash(includeArchived, Object.hashAll(excludeTypes));
}

class BankWithIcon {
  final Bank bank;
  final AppIcon? icon;
  const BankWithIcon(this.bank, this.icon);
}

class CategoryWithIcon {
  final Category category;
  final AppIcon? icon;
  const CategoryWithIcon(this.category, this.icon);
}

typedef AssetPurchaseItem = ({AssetPurchase purchase, Wallet? wallet});

// ------------------------------------------------------------------ transactions
class TransactionListItem {
  final TransactionEntry tx;
  final Wallet wallet;
  final Category? category;
  final AppIcon? categoryIcon;
  final Wallet? toWallet; // transfers only
  final PaymentPlan? plan;
  final AssetPurchase? assetPurchase;
  const TransactionListItem({
    required this.tx,
    required this.wallet,
    this.category,
    this.categoryIcon,
    this.toWallet,
    this.plan,
    this.assetPurchase,
  });

  LoanEntryKind? get loanKind => plan == null
      ? null
      : LoanEntryKind.forPlan(plan!.kind, repayment: tx.planPaymentId != null);

  String? get loanTitle {
    final person = normalizeLoanPerson(plan?.counterparty ?? '');
    return person.isEmpty ? null : loanKind?.title(person);
  }

  String? get loanNote {
    final title = loanTitle;
    final note = tx.note?.trim();
    if (title == null || note == null || note.isEmpty || note == title) {
      return null;
    }
    if (note == loanKind?.categoryName ||
        note == 'Debt to ${plan?.counterparty}' ||
        note == 'Loan to ${plan?.counterparty}') {
      return null;
    }
    return note;
  }
}

enum LoanEntryKind {
  borrow('Debt', CategoryType.income, 'Borrowed from'),
  repayDebt('Debt repayment', CategoryType.expense, 'Repayment to'),
  lend('Receivable', CategoryType.expense, 'Lent to'),
  receiveRepayment(
    'Receivable repayment',
    CategoryType.income,
    'Repayment from',
  );

  const LoanEntryKind(this.categoryName, this.categoryType, this._title);

  final String categoryName;
  final CategoryType categoryType;
  final String _title;

  bool get isRepayment => this == repayDebt || this == receiveRepayment;
  String title(String person) => '$_title $person';

  static LoanEntryKind? forPlan(PlanKind kind, {required bool repayment}) =>
      switch (kind) {
        PlanKind.debt => repayment ? repayDebt : borrow,
        PlanKind.receivable => repayment ? receiveRepayment : lend,
        PlanKind.cardInstallment => null,
      };
}

class CategoryTotal {
  final int? categoryId; // null = uncategorised
  final String? categoryName;
  final String currency;
  final int totalMinor;
  const CategoryTotal({
    required this.categoryId,
    required this.categoryName,
    required this.currency,
    required this.totalMinor,
  });
}

class PeriodSummary {
  final String currency;
  final int incomeMinor, expenseMinor;
  const PeriodSummary({
    required this.currency,
    required this.incomeMinor,
    required this.expenseMinor,
  });
  int get netMinor => incomeMinor - expenseMinor;
}

// ----------------------------------------------------------------------- budgets
class BudgetProgress {
  final int budgetId;
  final String name, currency, periodStart, periodEnd;
  final int? categoryId;
  final int? walletId;
  final List<int>? walletIds;
  final int budgetMinor, spentMinor, remainingMinor;
  final double usedPercent;
  final String status; // ok | warning | over
  final bool isCombined;
  final Set<String> missingRates;
  const BudgetProgress({
    this.isCombined = false,
    this.missingRates = const {},
    required this.budgetId,
    required this.name,
    required this.currency,
    required this.periodStart,
    required this.periodEnd,
    required this.budgetMinor,
    required this.spentMinor,
    required this.remainingMinor,
    required this.usedPercent,
    required this.status,
    this.categoryId,
    this.walletId,
    this.walletIds,
  });
}

class CreditCardSummary {
  final int walletId;
  final String name, currency;
  final String? bankName, color;
  final int? iconId, creditLimitMinor, statementDay, releaseDay, dueDay;
  final int balanceMinor; // negative = you owe the bank
  const CreditCardSummary({
    required this.walletId,
    required this.name,
    required this.currency,
    required this.balanceMinor,
    this.bankName,
    this.color,
    this.iconId,
    this.creditLimitMinor,
    this.statementDay,
    this.releaseDay,
    this.dueDay,
  });

  static int usedFromBalance(int balanceMinor) =>
      balanceMinor < 0 ? -balanceMinor : 0;

  int get usedMinor => usedFromBalance(balanceMinor);
  int? get availableMinor =>
      creditLimitMinor == null ? null : creditLimitMinor! - usedMinor;
}

class CardScheduleItem {
  final int walletId, daysLeft;
  final String walletName, nextDate; // nextDate: 'YYYY-MM-DD'
  final CardEvent event;
  const CardScheduleItem({
    required this.walletId,
    required this.walletName,
    required this.event,
    required this.nextDate,
    required this.daysLeft,
  });
}

class DueReminder {
  final int reminderId, walletId, daysBefore, daysLeft;
  final String walletName, eventDate, remindTime;
  final String? bankName;
  final CardEvent event;
  const DueReminder({
    required this.reminderId,
    required this.walletId,
    required this.walletName,
    required this.event,
    required this.eventDate,
    required this.daysBefore,
    required this.remindTime,
    required this.daysLeft,
    this.bankName,
  });
}

extension TransactionDates on TransactionEntry {
  DateTime get occurredAtDate => fromDbLocal(occurredAt);
}

extension TransactionBookmarks on TransactionEntry {
  String? get bookmarkUnavailableReason {
    if (planId != null) return 'Plan transactions can’t be bookmarked.';
    if (toAmountMinor != null) {
      return 'Transfers with a separate received amount can’t be bookmarked.';
    }
    return null;
  }

  bool matchesBookmark(TxBookmark bookmark) =>
      bookmarkUnavailableReason == null &&
      bookmark.type == type &&
      bookmark.walletId == walletId &&
      bookmark.toWalletId == toWalletId &&
      bookmark.categoryId == categoryId &&
      bookmark.amountMinor == amountMinor &&
      bookmark.feeMinor == (type == TxType.transfer ? feeMinor : 0) &&
      bookmark.note == note &&
      bookmark.description == description &&
      bookmark.installmentJson == null;
}

// ------------------------------------------------------------------ receivables
String normalizeLoanPerson(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ');

String loanPersonKey(String name) => normalizeLoanPerson(name).toLowerCase();

class ReceivableRow {
  final int planId;
  final String counterparty, currency, symbol;
  final int principalMinor, leftMinor, minorUnit;
  const ReceivableRow({
    required this.planId,
    required this.counterparty,
    required this.currency,
    required this.symbol,
    required this.minorUnit,
    required this.principalMinor,
    required this.leftMinor,
  });

  int get paidMinor => principalMinor - leftMinor;
}
