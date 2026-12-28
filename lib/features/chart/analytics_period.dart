import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/converters.dart';

enum AnalyticsPeriod {
  week('Weekly'),
  month('Monthly'),
  year('Yearly'),
  custom('Period');

  const AnalyticsPeriod(this._budgetLabel);
  final String _budgetLabel;
  String get budgetLabel => tr(_budgetLabel);

  BudgetPeriod? get budgetPeriod => switch (this) {
    week => BudgetPeriod.weekly,
    month => BudgetPeriod.monthly,
    year => BudgetPeriod.yearly,
    custom => null,
  };

  /// Partition just the selected dates. A calendar week at either edge of
  /// a month contributes only the days that belong to that month.
  List<DateTimeRange> bucketsFor(DateTimeRange range) {
    final DateTime Function(DateTime) nextBoundary;
    switch (this) {
      case week:
        nextBoundary = (day) => DateUtils.addDaysToDate(day, 1);
      case month:
        nextBoundary = (day) => DateUtils.addDaysToDate(day, 8 - day.weekday);
      case year:
        nextBoundary = (day) => DateTime(day.year, day.month + 1);
      case custom:
        return range.trendBuckets;
    }
    final buckets = <DateTimeRange>[];
    var start = range.start;
    while (!start.isAfter(range.end)) {
      final next = nextBoundary(start);
      buckets.add(
        DateTimeRange(
          start: start,
          end: next.isAfter(range.end)
              ? range.end
              : DateUtils.addDaysToDate(next, -1),
        ),
      );
      start = next;
    }
    return buckets;
  }

  String bucketLabel(
    DateTimeRange range, {
    required bool last,
  }) => switch (this) {
    week =>
      '${DateFormat.E(appLocaleName).format(range.start)}\n${range.start.day}',
    month =>
      range.start == range.end
          ? '${range.start.day}'
          : '${range.start.day}–${range.end.day}',
    year => DateFormat.MMM(appLocaleName).format(range.start),
    custom => DateFormat.MMMd(
      appLocaleName,
    ).format(last ? range.end : range.start),
  };

  DateTimeRange rangeStartingAt(DateTime start) => DateTimeRange(
    start: start,
    end: DateUtils.addDaysToDate(shift(start, 1), -1),
  );

  DateTime startOf(DateTime date) => switch (this) {
    week => DateTime(date.year, date.month, date.day - date.weekday + 1),
    month => DateTime(date.year, date.month),
    year => DateTime(date.year),
    custom => DateUtils.dateOnly(date),
  };

  // Use local calendar dates so a clock change never shifts a boundary.
  DateTime shift(DateTime start, int offset) => switch (this) {
    week => DateTime(start.year, start.month, start.day + 7 * offset),
    month => DateTime(start.year, start.month + offset, start.day),
    year => DateTime(start.year + offset, start.month, start.day),
    custom => DateUtils.addDaysToDate(start, offset),
  };

  int daysThrough(DateTime start, DateTime today) {
    final end = shift(start, 1);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final until = today.isBefore(start) || end.isBefore(tomorrow)
        ? end
        : tomorrow;
    return _daysBetween(start, until);
  }

  String label(DateTime start) {
    if (this == year) return '${start.year}';
    if (this == month) {
      return DateFormat.yMMM(appLocaleName).format(start);
    }
    final day = DateFormat.MMMd(appLocaleName);
    if (this == custom) return day.format(start);
    final end = DateTime(start.year, start.month, start.day + 6);
    return '${day.format(start)} – ${DateFormat.yMMMd(appLocaleName).format(end)}';
  }
}

int _daysBetween(DateTime start, DateTime end) => DateTime.utc(
  end.year,
  end.month,
  end.day,
).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

/// Date pickers include the last day. Database filters use an exclusive end.
extension AnalyticsRange on DateTimeRange {
  DateTime get endExclusive => DateUtils.addDaysToDate(end, 1);
  int get dayCount => _daysBetween(start, endExclusive);
  String get durationLabel =>
      dayCount == 1 ? tr('1 day') : tr('{0} days', [dayCount]);

  List<DateTimeRange> get trendBuckets {
    final days = dayCount;
    final count = math.min(5, days);
    DateTime boundary(int i) =>
        DateUtils.addDaysToDate(start, (i * days / count).round());
    return [
      for (var i = 0; i < count; i++)
        DateTimeRange(
          start: boundary(i),
          end: DateUtils.addDaysToDate(boundary(i + 1), -1),
        ),
    ];
  }

  /// Estimate each limit separately, respecting the actual length of each
  /// budget cycle. Round once to the currency's minor unit.
  int proratedLimit(int amountMinor, BudgetPeriod frequency, int startDay) {
    final period = switch (frequency) {
      BudgetPeriod.weekly => AnalyticsPeriod.week,
      BudgetPeriod.monthly => AnalyticsPeriod.month,
      BudgetPeriod.yearly => AnalyticsPeriod.year,
    };
    var cycle = period == AnalyticsPeriod.month
        ? DateTime(
            start.year,
            start.month - (start.day < startDay ? 1 : 0),
            startDay,
          )
        : period.startOf(start);
    final until = endExclusive;
    var fraction = 0.0;
    while (cycle.isBefore(until)) {
      final next = period.shift(cycle, 1);
      final overlap = _daysBetween(
        cycle.isBefore(start) ? start : cycle,
        next.isAfter(until) ? until : next,
      );
      fraction += overlap / _daysBetween(cycle, next);
      cycle = next;
    }
    return (amountMinor * fraction).round();
  }
}
