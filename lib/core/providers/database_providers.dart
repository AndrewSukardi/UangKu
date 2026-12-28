// Riverpod wiring for the database. No code generation needed.
//
//   pubspec:  flutter pub add flutter_riverpod
//   main.dart:
//     void main() => runApp(const ProviderScope(child: MyApp()));
//   Root widget (runs the catch-up jobs once):
//     ref.watch(appStartupProvider);
//
//   Widgets:
//     final balances = ref.watch(walletBalancesProvider);      // AsyncValue<List<WalletBalance>>
//     await ref.read(transactionsDaoProvider).addEntry(...);   // writes: use read
//
//   Tests:
//     ProviderScope(overrides: [
//       appDatabaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
//     ], child: ...)
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/card_billing.dart';
import '../database/daos/asset_purchases_dao.dart';
import '../database/daos/banks_dao.dart';
import '../database/daos/budgets_dao.dart';
import '../database/exchange_rates.dart';
import '../database/daos/categories_dao.dart';
import '../database/daos/icons_dao.dart';
import '../database/daos/transactions_dao.dart';
import '../database/daos/wallets_dao.dart';
import '../database/daos/plans_dao.dart';
import '../database/daos/credit_cards_dao.dart';
import 'local_day.dart';

// ============================================================ database + DAOs
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final iconsDaoProvider = Provider<IconsDao>(
  (ref) => ref.watch(appDatabaseProvider).iconsDao,
);
final banksDaoProvider = Provider<BanksDao>(
  (ref) => ref.watch(appDatabaseProvider).banksDao,
);
final walletsDaoProvider = Provider<WalletsDao>(
  (ref) => ref.watch(appDatabaseProvider).walletsDao,
);
final categoriesDaoProvider = Provider<CategoriesDao>(
  (ref) => ref.watch(appDatabaseProvider).categoriesDao,
);
final transactionsDaoProvider = Provider<TransactionsDao>(
  (ref) => ref.watch(appDatabaseProvider).transactionsDao,
);
final budgetsDaoProvider = Provider<BudgetsDao>(
  (ref) => ref.watch(appDatabaseProvider).budgetsDao,
);
final plansDaoProvider = Provider<PlansDao>(
  (ref) => ref.watch(appDatabaseProvider).plansDao,
);

final creditCardsDaoProvider = Provider<CreditCardsDao>(
  (ref) => ref.watch(appDatabaseProvider).creditCardsDao,
);

final assetPurchasesDaoProvider = Provider<AssetPurchasesDao>(
  (ref) => ref.watch(appDatabaseProvider).assetPurchasesDao,
);

final assetPurchaseCountProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(assetPurchasesDaoProvider).watchPurchaseCount(),
);

final assetPurchasesProvider =
    StreamProvider.autoDispose<List<AssetPurchaseItem>>(
      (ref) => ref.watch(assetPurchasesDaoProvider).watchPurchasesWithWallet(),
    );

final bookmarksProvider = StreamProvider<List<TxBookmark>>(
  (ref) => ref.watch(transactionsDaoProvider).watchBookmarks(),
);

final recurringRulesProvider = StreamProvider<List<RecurringRule>>(
  (ref) => ref.watch(transactionsDaoProvider).watchRules(),
);

/// Catch-up jobs for every app start: post installments whose charge date has arrived
/// and heal loan statuses. Watch it once in the root widget. After the app resumes on a
/// new day, call ref.invalidate(appStartupProvider) (and budgetProgressProvider).
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.read(plansDaoProvider).postDueCardPayments();
});
// ================================================================= icons / pickers
final iconsProvider = StreamProvider.autoDispose<List<AppIcon>>(
  (ref) => ref.watch(iconsDaoProvider).watchIcons(),
);

/// Provider picker. Examples:
///   ref.watch(banksProvider((search: null, forWalletType: WalletType.ewallet)))
///   ref.watch(banksProvider((search: 'ja', forWalletType: null)))
/// (search is case-insensitive; archived banks are hidden)
typedef BankQuery = ({String? search, WalletType? forWalletType});

final banksProvider = StreamProvider.autoDispose
    .family<List<BankWithIcon>, BankQuery>(
      (ref, q) => ref
          .watch(banksDaoProvider)
          .watchBanks(search: q.search, forWalletType: q.forWalletType),
    );

final rateBookProvider = StreamProvider.autoDispose<RateBook>(
  (ref) => ref.watch(appDatabaseProvider).watchRates(),
);

final currenciesProvider = StreamProvider.autoDispose<List<Currency>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(
    db.currencies,
  )..orderBy([(row) => OrderingTerm.asc(row.code)])).watch();
});

final activeWalletNamesProvider = StreamProvider.autoDispose<List<String>>(
  (ref) => ref.watch(walletsDaoProvider).watchActiveNames(),
);
// ======================================================================== wallets
final walletsWithIconProvider = StreamProvider.autoDispose
    .family<List<WalletWithIcon>, WalletFilter>((ref, filter) {
      return ref
          .watch(walletsDaoProvider)
          .watchWalletsWithIcon(
            includeArchived: filter.includeArchived,
            excludeTypes: filter.excludeTypes,
          );
    });

final walletBalancesProvider = StreamProvider.autoDispose<List<WalletBalance>>(
  (ref) => ref.watch(walletsDaoProvider).watchWalletBalances(),
);

final walletBalanceProvider = StreamProvider.autoDispose
    .family<WalletBalance?, int>(
      (ref, walletId) =>
          ref.watch(walletsDaoProvider).watchWalletBalance(walletId),
    );

final walletReconciliationsProvider = StreamProvider.autoDispose
    .family<List<WalletReconciliation>, int?>(
      (ref, id) => ref.watch(walletsDaoProvider).watchReconciliations(id),
    );

/// {'IDR': 12500000, 'USD': 30000}
final netWorthProvider = StreamProvider.autoDispose<Map<String, int>>(
  (ref) => ref.watch(walletsDaoProvider).watchNetWorth(),
);

/// Wallets + receivables - debts.
final netWorthWithPlansProvider = StreamProvider.autoDispose<Map<String, int>>(
  (ref) => ref.watch(walletsDaoProvider).watchNetWorthWithPlans(),
);

// ===================================================================== categories
/// Pass null for both income and expense categories.
final categoriesProvider = StreamProvider.autoDispose
    .family<List<CategoryWithIcon>, CategoryType?>(
      (ref, type) =>
          ref.watch(categoriesDaoProvider).watchCategoriesWithIcon(type: type),
    );

// ================================================================== transactions
/// Value-equality filter so family providers cache correctly.
class TransactionFilter {
  final DateTime? from;
  final DateTime? toExclusive;
  final int? walletId, categoryId, limit;
  final TxType? type;
  final Set<int> walletIds;
  final Set<TxType> types;
  final bool includeLoans;
  final Set<DateTime> months;
  const TransactionFilter({
    this.from,
    this.toExclusive,
    this.walletId,
    this.categoryId,
    this.type,
    this.limit,
    this.walletIds = const {},
    this.types = const {},
    this.includeLoans = false,
    this.months = const {},
  });

  /// Whole calendar month, e.g. TransactionFilter.month(DateTime.now()).
  factory TransactionFilter.month(
    DateTime d, {
    int? walletId,
    int? categoryId,
    TxType? type,
  }) => TransactionFilter(
    from: DateTime(d.year, d.month),
    toExclusive: DateTime(d.year, d.month + 1),
    walletId: walletId,
    categoryId: categoryId,
    type: type,
  );

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      other.from == from &&
      other.toExclusive == toExclusive &&
      other.walletId == walletId &&
      other.categoryId == categoryId &&
      other.type == type &&
      setEquals(other.walletIds, walletIds) &&
      setEquals(other.types, types) &&
      other.includeLoans == includeLoans &&
      setEquals(other.months, months) &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(
    from,
    toExclusive,
    walletId,
    categoryId,
    type,
    limit,
    Object.hashAllUnordered(walletIds),
    Object.hashAllUnordered(types),
    includeLoans,
    Object.hashAllUnordered(months),
  );
}

final transactionMonthsProvider = StreamProvider.autoDispose<List<DateTime>>(
  (ref) => ref.watch(transactionsDaoProvider).watchTransactionMonths(),
);

final transactionsProvider = StreamProvider.autoDispose
    .family<List<TransactionListItem>, TransactionFilter>(
      (ref, f) => ref
          .watch(transactionsDaoProvider)
          .watchTransactions(
            from: f.from,
            toExclusive: f.toExclusive,
            walletId: f.walletId,
            categoryId: f.categoryId,
            type: f.type,
            limit: f.limit,
            walletIds: f.walletIds,
            types: f.types,
            includeLoans: f.includeLoans,
            months: f.months,
          ),
    );

final recentTransactionsProvider =
    StreamProvider.autoDispose<List<TransactionListItem>>(
      (ref) => ref.watch(transactionsDaoProvider).watchRecent(),
    );

/// Income / expense per currency for the month containing the given date.
final monthSummaryProvider = StreamProvider.autoDispose
    .family<List<PeriodSummary>, DateTime>(
      (ref, month) => ref
          .watch(transactionsDaoProvider)
          .watchSummary(
            from: DateTime(month.year, month.month),
            toExclusive: DateTime(month.year, month.month + 1),
          ),
    );

final daySummaryProvider = StreamProvider.autoDispose
    .family<({int income, int expense}), ({int? walletId, String currency})>(
      (ref, a) => ref
          .watch(transactionsDaoProvider)
          .watchDaySummary(walletId: a.walletId, currency: a.currency),
    );

/// Pie-chart data: (type, any date in the month).
final categoryTotalsProvider = StreamProvider.autoDispose
    .family<List<CategoryTotal>, (TxType, DateTime)>(
      (ref, args) => ref
          .watch(transactionsDaoProvider)
          .watchTotalsByCategory(
            type: args.$1,
            from: DateTime(args.$2.year, args.$2.month),
            toExclusive: DateTime(args.$2.year, args.$2.month + 1),
          ),
    );

// ======================================================================== budgets
final activeBudgetsProvider = StreamProvider.autoDispose<List<Budget>>(
  (ref) => ref.watch(budgetsDaoProvider).watchBudgets(),
);

final budgetProgressProvider = StreamProvider.autoDispose<List<BudgetProgress>>(
  (ref) => ref.watch(budgetsDaoProvider).watchProgress(),
);

// ================================================================== credit cards
final cardAlertsProvider = StreamProvider.autoDispose<List<CardAlert>>(
  (ref) => ref.watch(creditCardsDaoProvider).watchPaymentAlerts(),
);

final creditCardsProvider = StreamProvider.autoDispose<List<CreditCardSummary>>(
  (ref) => ref.watch(creditCardsDaoProvider).watchCards(),
);

final cardScheduleProvider = StreamProvider.autoDispose<List<CardScheduleItem>>(
  (ref) => ref.watch(creditCardsDaoProvider).watchSchedule(),
);

/// Reminders that should fire now (not a stream: read it from your notification job).
final dueCardRemindersProvider = FutureProvider.autoDispose<List<DueReminder>>(
  (ref) => ref.watch(creditCardsDaoProvider).dueReminders(),
);

final cardStatementsProvider = StreamProvider.autoDispose
    .family<List<CardStatement>, int>(
      (ref, walletId) =>
          ref.watch(creditCardsDaoProvider).watchStatements(walletId),
    );

final cardRemindersProvider = StreamProvider.autoDispose
    .family<List<CardReminder>, int>(
      (ref, walletId) =>
          ref.watch(creditCardsDaoProvider).watchReminders(walletId),
    );

final loanCounterpartiesProvider = StreamProvider.autoDispose<List<String>>(
  (ref) => ref.watch(transactionsDaoProvider).watchLoanPeople(),
);

final openDebtsProvider = StreamProvider.autoDispose<List<ReceivableRow>>(
  (ref) => ref.watch(transactionsDaoProvider).watchOpenPlans(PlanKind.debt),
);

final openReceivablesProvider = StreamProvider.autoDispose<List<ReceivableRow>>(
  (ref) =>
      ref.watch(transactionsDaoProvider).watchOpenPlans(PlanKind.receivable),
);

// ======================================================================== plans
/// kind: debt (hutang) / receivable (piutang) / cardInstallment / null = all.
typedef PlanQuery = ({PlanKind? kind, int? walletId});

final plansProvider = StreamProvider.autoDispose
    .family<List<PlanSummary>, PlanQuery>(
      (ref, q) => ref
          .watch(plansDaoProvider)
          .watchPlans(kind: q.kind, walletId: q.walletId),
    );

final debtPlansProvider = StreamProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.watch(plansDaoProvider).watchPlans(kind: PlanKind.debt),
);

final loanWalletsProvider = StreamProvider.autoDispose<Map<int, Set<int>>>(
  (ref) => ref.watch(plansDaoProvider).watchLoanWallets(),
);

final receivablePlansProvider = StreamProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.watch(plansDaoProvider).watchPlans(kind: PlanKind.receivable),
);

/// Installments of one card, or of all cards when null.
final cardInstallmentPlansProvider = StreamProvider.autoDispose
    .family<List<PlanSummary>, int?>(
      (ref, cardWalletId) => ref
          .watch(plansDaoProvider)
          .watchPlans(kind: PlanKind.cardInstallment, walletId: cardWalletId),
    );

final activeCardInstallmentsProvider = StreamProvider.autoDispose
    .family<List<CardInstallmentProgress>, int>(
      (ref, id) => ref
          .watch(plansDaoProvider)
          .watchActiveCardInstallments(id, ref.watch(localDayProvider)),
    );

final planPaymentsProvider = StreamProvider.autoDispose
    .family<List<PlanPaymentStatus>, int>(
      (ref, planId) => ref.watch(plansDaoProvider).watchPayments(planId),
    );

final monthlyLoadProvider = StreamProvider.autoDispose<List<MonthLoad>>(
  (ref) => ref.watch(plansDaoProvider).watchMonthlyLoad(),
);

/// History of one plan (disbursement + payments).
final planTransactionsProvider = StreamProvider.autoDispose
    .family<List<TransactionListItem>, int>(
      (ref, planId) =>
          ref.watch(transactionsDaoProvider).watchTransactions(planId: planId),
    );
