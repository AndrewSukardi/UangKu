import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_calendar.dart';

import 'chart_components.dart';
import 'chart_transactions.dart';

enum _DayActivity {
  income('Income'),
  expense('Expense'),
  both('Income and expense');

  const _DayActivity(this._label);
  final String _label;
  String get label => tr(_label);

  Color color(BuildContext context) => switch (this) {
    income => context.extra.blue.foreground,
    expense => context.extra.error.onContainer,
    both => context.extra.lavender.foreground,
  };
}

class ChartCalendar extends ConsumerWidget {
  const ChartCalendar({
    super.key,
    required this.day,
    required this.currencies,
    required this.onDayChanged,
  });

  final DateTime day;
  final Map<String, Currency> currencies;
  final ValueChanged<DateTime> onDayChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(transactionsProvider(TransactionFilter.month(day)));
    final entries = feed.value ?? const <TransactionListItem>[];
    final types = <int, Set<TxType>>{};
    final visible = <TransactionListItem>[];
    for (final entry in entries) {
      final date = entry.tx.occurredAtDate;
      types.putIfAbsent(date.day, () => {}).add(entry.tx.type);
      if (DateUtils.isSameDay(date, day)) visible.add(entry);
    }

    return CustomScrollView(
      key: const PageStorageKey('chart-calendar'),
      slivers: [
        SliverToBoxAdapter(
          child: Reveal(
            child: Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space8,
              ),
              child: ChartSurface(
                padding: const EdgeInsets.all(AppDimensions.space8),
                child: Column(
                  children: [
                    AppCalendar(
                      month: DateTime(day.year, day.month),
                      selectedDate: day,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100, 12, 31),
                      onDateSelected: onDayChanged,
                      onMonthChanged: (month) => onDayChanged(
                        DateTime(
                          month.year,
                          month.month,
                          math.min(
                            day.day,
                            DateUtils.getDaysInMonth(month.year, month.month),
                          ),
                        ),
                      ),
                      selectableDay: (date) => types.containsKey(date.day),
                      activityFor: (date) =>
                          _activityFor(context, types[date.day]),
                    ),
                    const SizedBox(height: AppDimensions.space8),
                    Padding(
                      padding: const EdgeInsets.all(AppDimensions.space8),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppDimensions.space16,
                        runSpacing: AppDimensions.space8,
                        children: [
                          for (final activity in _DayActivity.values)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: AppDimensions.space4,
                              children: [
                                CalendarDot(activity.color(context)),
                                Text(
                                  activity == _DayActivity.both
                                      ? context.tr('Both')
                                      : activity.label,
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Reveal(
            child: TransactionSummary(
              entries: feed.hasValue && !feed.hasError ? visible : null,
              currencies: currencies,
              compact: true,
            ),
          ),
        ),
        if (feed.hasError || !feed.hasValue || visible.isEmpty)
          SliverToBoxAdapter(
            child: Reveal(
              child: ChartNotice(
                feed.hasError
                    ? context.tr('Could not load transactions.')
                    : !feed.hasValue
                    ? context.tr('Loading transactions…')
                    : context.tr('No transactions on this day.'),
              ),
            ),
          )
        else
          ChartTransactions(
            entries: visible,
            currencies: currencies,
            showDayHeading: false,
          ),
        chartBottomSpace,
      ],
    );
  }

  CalendarActivity? _activityFor(BuildContext context, Set<TxType>? dayTypes) {
    if (dayTypes == null) return null;
    final activity = switch ((
      dayTypes.contains(TxType.income),
      dayTypes.contains(TxType.expense),
    )) {
      (true, true) => _DayActivity.both,
      (true, false) => _DayActivity.income,
      (false, true) => _DayActivity.expense,
      _ => null,
    };
    return (
      color: activity?.color(context),
      label: [
        ?activity?.label,
        if (dayTypes.contains(TxType.transfer)) context.tr('Transfer'),
      ].join(', '),
    );
  }
}
