import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_date_picker.dart';

import 'analytics_period.dart';

class AnalyticsPicker extends StatelessWidget {
  const AnalyticsPicker({
    super.key,
    required this.period,
    required this.range,
    required this.onChanged,
  }) : assert(period == AnalyticsPeriod.custom || range != null);

  final AnalyticsPeriod period;
  final DateTimeRange? range;
  final ValueChanged<DateTimeRange> onChanged;

  Future<void> _change(BuildContext context) async {
    final first = DateTime(1900);
    final last = period == AnalyticsPeriod.custom
        ? DateTime(2100, 12, 31)
        : DateUtils.dateOnly(DateTime.now());
    DateTimeRange? picked;
    if (period == AnalyticsPeriod.custom || period == AnalyticsPeriod.week) {
      final week = period == AnalyticsPeriod.week;
      picked = await showAppDateRangePicker(
        context,
        firstDate: first,
        lastDate: week ? calendarWeek(last).end : last,
        initialDateRange: range,
        selectWeek: week,
      );
    } else {
      final start = await showAppMonthYearPicker(
        context,
        initialDate: range!.start,
        firstYear: first.year,
        lastYear: last.year,
        lastMonth: last.month,
        yearOnly: period == AnalyticsPeriod.year,
      );
      if (start != null) picked = period.rangeStartingAt(start);
    }
    if (context.mounted && picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final custom = period == AnalyticsPeriod.custom;
    final selected = range;
    final label = selected == null
        ? context.tr('Select date range')
        : switch (period) {
            AnalyticsPeriod.month => DateFormat.yMMMM(
              appLocaleName,
            ).format(selected.start),
            AnalyticsPeriod.year => '${selected.start.year}',
            _ => calendarRangeLabel(selected),
          };
    final colors = context.colors;
    final picker = TextButton(
      onPressed: () => _change(context),
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(
          horizontal: custom ? AppDimensions.space16 : 0,
          vertical: AppDimensions.space8,
        ),
        minimumSize: const Size(0, AppDimensions.touchTarget),
        foregroundColor: colors.onSurface,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context);
          final compact =
              period == AnalyticsPeriod.week &&
              constraints.maxWidth < scale.scale(240);
          final showCalendar =
              !custom && (!compact || constraints.maxWidth >= scale.scale(202));
          final style = compact
              ? context.text.labelSmall
              : context.text.labelMedium;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: compact ? AppDimensions.space4 : AppDimensions.space8,
            children: [
              if (showCalendar)
                Icon(
                  PhosphorIconsRegular.calendarBlank,
                  size: 16,
                  color: context.extra.primaryAction,
                ),
              Flexible(
                fit: custom ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  label,
                  textAlign: custom ? TextAlign.left : TextAlign.center,
                  style: style?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Icon(
                PhosphorIconsRegular.caretDown,
                size: 14,
                color: colors.onSurfaceVariant,
              ),
            ],
          );
        },
      ),
    );
    return RaisedSurface(
      shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
      child: custom ? picker : _withArrows(picker, selected!.start),
    );
  }

  Widget _withArrows(Widget picker, DateTime start) {
    final previous = period.shift(start, -1);
    final next = period.shift(start, 1);
    return Row(
      children: [
        IconButton(
          tooltip: tr('Previous {0}', [tr(period.name)]),
          onPressed: previous.year < 1900
              ? null
              : () => onChanged(period.rangeStartingAt(previous)),
          icon: const Icon(PhosphorIconsRegular.caretLeft),
        ),
        Expanded(child: picker),
        IconButton(
          tooltip: tr('Next {0}', [tr(period.name)]),
          onPressed: next.isAfter(DateTime.now())
              ? null
              : () => onChanged(period.rangeStartingAt(next)),
          icon: const Icon(PhosphorIconsRegular.caretRight),
        ),
      ],
    );
  }
}
