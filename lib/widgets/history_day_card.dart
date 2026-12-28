import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/reveal.dart';

typedef HistoryRow = ({DateTime time, Widget Function() build});

/// Keep the original row order for ties, with openings following transactions.
Map<DateTime, List<HistoryRow>> groupHistoryRows(List<HistoryRow> rows) {
  // History queries already return newest first. Only sort a copy if
  // additional rows (such as opening balances) break that order.
  var ordered = rows;
  for (var i = 1; i < rows.length; i++) {
    if (rows[i].time.isAfter(rows[i - 1].time)) {
      ordered = rows.toList();
      mergeSort(ordered, compare: (a, b) => b.time.compareTo(a.time));
      break;
    }
  }
  final groups = <DateTime, List<HistoryRow>>{};
  DateTime? day;
  late List<HistoryRow> bucket;
  for (final row in ordered) {
    if (!DateUtils.isSameDay(day, row.time)) {
      day = DateUtils.dateOnly(row.time);
      bucket = groups[day] ??= [];
    }
    bucket.add(row);
  }
  return groups;
}

String historyDayLabel(
  DateTime day,
  DateTime today, {
  bool includeWeekday = false,
}) {
  if (DateUtils.isSameDay(day, today)) return tr('Today');
  if (DateUtils.isSameDay(day, DateUtils.addDaysToDate(today, -1))) {
    return tr('Yesterday');
  }
  return includeWeekday
      ? (isChinese
                ? DateFormat.yMMMEd()
                : DateFormat('EEE, d MMM y', appLocaleName))
            .format(day)
      : DateFormat.yMMMd(appLocaleName).format(day);
}

class HistoryDayCard extends StatelessWidget {
  const HistoryDayCard({
    super.key,
    required this.label,
    required this.first,
    required this.rows,
  });

  final String? label;
  final bool first;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: first ? AppDimensions.space8 : AppDimensions.space16,
    ),
    child: Reveal(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label case final heading?) ...[
            Semantics(
              header: true,
              child: Text(
                heading,
                style: context.text.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
          ],
          RaisedSurface(
            child: Column(
              children: [
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
