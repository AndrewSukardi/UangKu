import 'package:flutter/material.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'analytics_period.dart';

/// A single pass over the selected period and the previous comparison period.
/// Every metric uses the same rounded amount for a given transaction.
class CombinedCashFlow {
  CombinedCashFlow({
    required List<DateTimeRange> ranges,
    required Iterable<TransactionListItem> entries,
    required RateBook rates,
    required String master,
  }) {
    final incomes = List.filled(ranges.length, 0);
    final expenses = List.filled(ranges.length, 0);
    final groups = <int?, CategoryTotal>{};
    final ends = [for (final range in ranges) toDbLocal(range.endExclusive)];
    final start = toDbLocal(ranges.first.start);
    int? prior = 0;
    for (final entry in entries) {
      final tx = entry.tx;
      if (tx.type == TxType.transfer) continue;
      final from = entry.wallet.currency;
      final value = rates.convert(tx.amountMinor, from, master, tx.occurredAt);
      if (tx.occurredAt.compareTo(start) < 0) {
        if (tx.type == TxType.expense && prior != null) {
          prior = value == null ? null : prior + value;
        }
        continue;
      }
      if (value == null) {
        missing.add(from);
        continue;
      }
      final index = ends.indexWhere((end) => tx.occurredAt.compareTo(end) < 0);
      if (index < 0) continue;
      if (tx.type == TxType.income) {
        incomes[index] += value;
      } else {
        expenses[index] += value;
        byCurrency[from] = (byCurrency[from] ?? 0) + value;
        groups[tx.categoryId] = CategoryTotal(
          categoryId: tx.categoryId,
          categoryName: entry.category?.name,
          categorySortOrder: entry.category?.sortOrder,
          currency: master,
          totalMinor: (groups[tx.categoryId]?.totalMinor ?? 0) + value,
        );
      }
    }
    previous = prior;
    totals = [
      for (var i = 0; i < ranges.length; i++)
        PeriodSummary(
          currency: master,
          incomeMinor: incomes[i],
          expenseMinor: expenses[i],
        ),
    ];
    categories = groups.values.toList()
      ..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));
  }

  final missing = <String>{};
  final byCurrency = <String, int>{};
  late final List<CategoryTotal> categories;
  late final List<PeriodSummary> totals;
  late final int? previous;
}
