import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';

typedef HomeSpending = ({CategoryWithIcon? category, int amount});

class HomeMonth {
  const HomeMonth(
    this.flow,
    this.today,
    this.spending, {
    this.missingRates = const {},
  });

  final Set<String> missingRates;

  final PeriodSummary flow, today;
  final List<HomeSpending> spending;

  factory HomeMonth.fromEntries(
    Iterable<TransactionListItem> entries,
    String currency,
    DateTime today, {
    RateBook? rates,
  }) {
    var income = 0, expenses = 0, dailyIncome = 0, dailyExpenses = 0;
    final categories = <int?, HomeSpending>{};
    final missing = <String>{};
    for (final entry in entries) {
      final tx = entry.tx;
      if (tx.type == TxType.transfer) continue;
      final from = entry.wallet.currency;
      if (rates == null && from != currency) continue;
      final amount = rates == null
          ? tx.amountMinor
          : rates.convert(tx.amountMinor, from, currency, tx.occurredAt);
      if (amount == null) {
        missing.add(from);
        continue;
      }
      final isToday = !tx.occurredAtDate.isBefore(today);
      switch (tx.type) {
        case TxType.transfer:
          continue;
        case TxType.income:
          income += amount;
          if (isToday) dailyIncome += amount;
        case TxType.expense:
          expenses += amount;
          if (isToday) dailyExpenses += amount;
          final category = entry.category;
          categories[tx.categoryId] = (
            category: category == null
                ? null
                : CategoryWithIcon(category, entry.categoryIcon),
            amount: (categories[tx.categoryId]?.amount ?? 0) + amount,
          );
      }
    }
    if (missing.isNotEmpty) {
      final native = HomeMonth.fromEntries(entries, currency, today);
      return HomeMonth(
        native.flow,
        native.today,
        native.spending,
        missingRates: missing,
      );
    }
    return HomeMonth(
      PeriodSummary(
        currency: currency,
        incomeMinor: income,
        expenseMinor: expenses,
      ),
      PeriodSummary(
        currency: currency,
        incomeMinor: dailyIncome,
        expenseMinor: dailyExpenses,
      ),
      categories.values.toList()..sort((a, b) => b.amount.compareTo(a.amount)),
    );
  }
}

final homeMonthProvider = Provider.autoDispose
    .family<AsyncValue<HomeMonth>, String>((ref, currency) {
      final today = ref.watch(localDayProvider);
      final rates = ref.watch(rateBookProvider).value;
      final filter = TransactionFilter(
        from: DateTime(today.year, today.month),
        toExclusive: DateTime(today.year, today.month, today.day + 1),
        types: const {TxType.income, TxType.expense},
      );
      return ref
          .watch(transactionsProvider(filter))
          .whenData(
            (entries) =>
                HomeMonth.fromEntries(entries, currency, today, rates: rates),
          );
    });

typedef HomePayment = ({
  DateTime due,
  WalletBalance wallet,
  RecurringRule? rule,
  int amount,
});

/// One next occurrence per active expense rule and outstanding card statement.
final homePaymentsProvider =
    Provider.autoDispose<AsyncValue<List<HomePayment>>>((ref) {
      final today = ref.watch(localDayProvider);
      final end = DateTime(today.year, today.month, today.day + 30);
      final balances = ref.watch(walletBalancesProvider).value;
      if (balances == null) return const AsyncLoading();
      final wallets = {for (final wallet in balances) wallet.walletId: wallet};
      return ref.watch(recurringRulesProvider).whenData((rules) {
        final payments = <HomePayment>[];
        for (final rule in rules) {
          final wallet = wallets[rule.walletId];
          if (!rule.isActive || rule.type != TxType.expense || wallet == null) {
            continue;
          }
          final due = DateTime.parse(rule.nextDueDate);
          if (due.isBefore(today) || due.isAfter(end)) continue;
          payments.add((
            due: due,
            wallet: wallet,
            rule: rule,
            amount: rule.amountMinor,
          ));
        }
        for (final wallet in wallets.values) {
          final due = wallet.dueDate;
          if (due == null || wallet.paymentDueMinor <= 0 || due.isAfter(end)) {
            continue;
          }
          payments.add((
            due: due,
            wallet: wallet,
            rule: null,
            amount: wallet.paymentDueMinor,
          ));
        }
        return payments..sort((a, b) => a.due.compareTo(b.due));
      });
    });
