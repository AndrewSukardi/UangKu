import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';

typedef CalendarActivity = ({Color? color, String label});

/// Monday-first month grid shared by the date picker and Analytics.
class AppCalendar extends StatefulWidget {
  const AppCalendar({
    super.key,
    required this.month,
    required this.firstDate,
    required this.lastDate,
    required this.onMonthChanged,
    required this.onDateSelected,
    this.selectedDate,
    this.selectedRange,
    this.showAdjacentDays = false,
    this.selectableDay,
    this.activityFor,
  }) : assert(selectedDate == null || selectedRange == null);

  final DateTime month;
  final DateTime? selectedDate;
  final DateTimeRange? selectedRange;
  final bool showAdjacentDays;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDateSelected;
  final bool Function(DateTime)? selectableDay;
  final CalendarActivity? Function(DateTime)? activityFor;

  @override
  State<AppCalendar> createState() => _AppCalendarState();
}

class _AppCalendarState extends State<AppCalendar> {
  static const _circleSize = AppDimensions.space32 + AppDimensions.space4;
  static DateFormat get _monthFormat => DateFormat.yMMMM(appLocaleName);
  static DateFormat get _dayFormat => DateFormat.yMMMMEEEEd(appLocaleName);
  bool _pickingMonth = false;

  double get _dayRowHeight =>
      _circleSize +
      AppDimensions.space4 +
      (widget.activityFor == null
          ? 0
          : AppDimensions.space4 + AppDimensions.space8);

  void _shiftMonth(int shift) {
    HapticFeedback.selectionClick();
    widget.onMonthChanged(DateUtils.addMonthsToMonthDate(widget.month, shift));
  }

  Widget _header(BuildContext context, BoxConstraints constraints) {
    final month = widget.month;
    final first = DateUtils.addMonthsToMonthDate(widget.firstDate, 0);
    final last = DateUtils.addMonthsToMonthDate(widget.lastDate, 0);
    final columnWidth = constraints.maxWidth / DateTime.daysPerWeek;
    final arrowWidth = math.max(columnWidth, AppDimensions.touchTarget);
    final arrowStyle = ButtonStyle(
      iconSize: const WidgetStatePropertyAll(AppDimensions.iconSize),
      minimumSize: const WidgetStatePropertyAll(
        Size.square(AppDimensions.touchTarget),
      ),
      visualDensity: VisualDensity.standard,
      overlayColor: Pressable.focusOverlay(context.theme.focusColor),
    );

    Widget monthArrow({required bool previous}) {
      final enabled = previous ? month.isAfter(first) : month.isBefore(last);
      // On narrow screens keep the targets 48 dp wide and center each glyph
      // over its column, measured from the trailing edge of the grid.
      final inset = (arrowWidth - columnWidth) * (previous ? 3 : 1);
      return SizedBox(
        width: arrowWidth,
        child: Center(
          child: IconButton(
            tooltip: previous
                ? context.tr('Previous month')
                : context.tr('Next month'),
            onPressed: enabled ? () => _shiftMonth(previous ? -1 : 1) : null,
            style: arrowStyle,
            padding: EdgeInsetsDirectional.only(
              start: math.min(
                inset,
                AppDimensions.touchTarget - AppDimensions.iconSize,
              ),
            ),
            icon: Icon(
              previous
                  ? PhosphorIconsBold.caretLeft
                  : PhosphorIconsBold.caretRight,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppDimensions.space8,
        bottom: AppDimensions.space8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              expanded: _pickingMonth,
              child: TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _pickingMonth = !_pickingMonth);
                },
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.onSurface,
                  padding: const EdgeInsets.all(AppDimensions.space8),
                ).merge(arrowStyle),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _monthFormat.format(month),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    AnimatedRotation(
                      turns: _pickingMonth ? 0 : -0.25,
                      duration: AppMotion.transitionFor(context),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        PhosphorIconsBold.caretDown,
                        color: context.extra.primaryAction,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!_pickingMonth) ...[
            monthArrow(previous: true),
            monthArrow(previous: false),
          ],
        ],
      ),
    );
  }

  Widget _grid(BuildContext context) {
    final month = widget.month;
    final offset = DateTime(month.year, month.month).weekday - DateTime.monday;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final weeks = widget.activityFor == null && !widget.showAdjacentDays
        ? 6
        : (offset + days + 6) ~/ 7;
    final today = DateUtils.dateOnly(DateTime.now());
    final range = widget.selectedRange;
    final start = range?.start ?? widget.selectedDate;
    final selected = start == null ? null : DateUtils.dateOnly(start);
    final rangeEnd = range == null ? null : DateUtils.dateOnly(range.end);
    final first = DateUtils.dateOnly(widget.firstDate);
    final last = DateUtils.dateOnly(widget.lastDate);
    final names = MaterialLocalizations.of(context).narrowWeekdays;
    final weekdays = [...names.skip(1), names.first];

    return SizedBox(
      key: ValueKey('grid-${month.year}-${month.month}'),
      height: AppDimensions.space32 + weeks * _dayRowHeight,
      child: Column(
        children: [
          SizedBox(
            height: AppDimensions.space32,
            child: Row(
              children: [
                for (final day in weekdays)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          day,
                          style: context.text.labelMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var row = 0; row < weeks; row++)
            SizedBox(
              height: _dayRowHeight,
              child: Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _dayCell(
                        context,
                        row * 7 + column - offset + 1,
                        days,
                        first,
                        last,
                        selected,
                        rangeEnd,
                        today,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _dayCell(
    BuildContext context,
    int number,
    int days,
    DateTime first,
    DateTime last,
    DateTime? selectedDate,
    DateTime? rangeEnd,
    DateTime today,
  ) {
    final adjacent = number < 1 || number > days;
    if (adjacent && !widget.showAdjacentDays) return const SizedBox.shrink();
    final date = DateTime(widget.month.year, widget.month.month, number);
    final enabled =
        !date.isBefore(first) &&
        !date.isAfter(last) &&
        (widget.selectableDay?.call(date) ?? true);
    final isStart = rangeEnd != null && date == selectedDate;
    final isEnd = date == rangeEnd;
    final selected = enabled && (date == selectedDate || isEnd);
    final inRange =
        selectedDate != null &&
        rangeEnd != null &&
        !date.isBefore(selectedDate) &&
        !date.isAfter(rangeEnd);
    final activity = widget.activityFor?.call(date);
    final marker = activity?.color;
    final colors = context.colors;
    final numberLabel = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('${date.day}'),
    );

    final button = TextButton(
      onPressed: enabled
          ? () {
              HapticFeedback.selectionClick();
              widget.onDateSelected(date);
            }
          : null,
      style:
          TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: selected
                ? colors.onPrimary
                : inRange
                ? colors.onPrimaryContainer
                : adjacent
                ? colors.onSurfaceVariant
                : colors.onSurface,
            disabledForegroundColor: colors.brightness == Brightness.dark
                ? Colors.grey.shade500
                : Colors.grey.shade600,
            textStyle: context.text.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
            shape: const CircleBorder(),
          ).copyWith(
            overlayColor: Pressable.focusOverlay(context.theme.focusColor),
          ),
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: _circleSize,
                height: _circleSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? colors.primary : null,
                  border: date == today && !selected
                      ? Border.all(
                          color: context.extra.primaryAction,
                          width: 1.5,
                        )
                      : null,
                ),
                child: SizedBox.square(
                  dimension: AppDimensions.space24,
                  child: numberLabel,
                ),
              ),
              if (widget.activityFor != null) ...[
                const SizedBox(height: AppDimensions.space4),
                SizedBox(
                  height: AppDimensions.space8,
                  child: marker == null ? null : CalendarDot(marker),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      key: ValueKey(date),
      label: [
        _dayFormat.format(date),
        if (isStart) context.tr('Start date'),
        if (isEnd) context.tr('End date'),
        if (inRange && !isStart && !isEnd) context.tr('In selected range'),
        ?activity?.label,
      ].join(', '),
      selected: selected || inRange,
      child: inRange && selectedDate != rangeEnd
          ? Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned.fill(
                  child: Align(
                    alignment: isStart
                        ? AlignmentDirectional.centerEnd
                        : isEnd
                        ? AlignmentDirectional.centerStart
                        : Alignment.center,
                    child: FractionallySizedBox(
                      widthFactor: isStart || isEnd ? 0.5 : 1,
                      child: SizedBox(
                        height: _circleSize - AppDimensions.space8,
                        child: ColoredBox(color: colors.primaryContainer),
                      ),
                    ),
                  ),
                ),
                button,
              ],
            )
          : button,
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LayoutBuilder(builder: _header),
      AnimatedSwitcher(
        duration: AppMotion.transitionFor(context),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOutCubic,
        child: _pickingMonth
            ? CalendarWheels(
                month: widget.month,
                firstYear: widget.firstDate.year,
                lastYear: widget.lastDate.year,
                height: AppDimensions.space32 + 6 * _dayRowHeight,
                onChanged: widget.onMonthChanged,
              )
            : _grid(context),
      ),
    ],
  );
}

/// The calendar header and standalone period pickers share the same wheels.
class CalendarWheels extends StatelessWidget {
  const CalendarWheels({
    super.key,
    required this.month,
    required this.firstYear,
    required this.lastYear,
    required this.onChanged,
    this.yearOnly = false,
    this.height =
        AppDimensions.space32 +
        6 * (AppDimensions.space32 + AppDimensions.space8),
  });

  final DateTime month;
  final int firstYear, lastYear;
  final ValueChanged<DateTime> onChanged;
  final bool yearOnly;
  final double height;

  static final _months = [
    for (var month = 1; month <= 12; month++)
      DateFormat.MMMM(appLocaleName).format(DateTime(2000, month)),
  ];

  @override
  Widget build(BuildContext context) {
    final years = [
      for (var year = firstYear; year <= lastYear; year++) '$year',
    ];
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: Container(
              height: AppDimensions.space32 + AppDimensions.space8,
              margin: AppDimensions.formHorizontalPadding,
              decoration: BoxDecoration(
                color: context.colors.secondaryContainer,
                borderRadius: AppDimensions.controlRadius,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!yearOnly)
                Flexible(
                  child: _CalendarWheel(
                    width: 150,
                    labels: _months,
                    initial: month.month - 1,
                    loop: true,
                    onChanged: (index) =>
                        onChanged(DateTime(month.year, index + 1)),
                  ),
                ),
              Flexible(
                child: _CalendarWheel(
                  width: 100,
                  labels: years,
                  initial: (month.year - firstYear).clamp(0, years.length - 1),
                  onChanged: (index) => onChanged(
                    DateTime(firstYear + index, yearOnly ? 1 : month.month),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class CalendarDot extends StatelessWidget {
  const CalendarDot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppDimensions.space8,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

class _CalendarWheel extends StatefulWidget {
  const _CalendarWheel({
    required this.labels,
    required this.initial,
    required this.width,
    required this.onChanged,
    this.loop = false,
  });

  final List<String> labels;
  final int initial;
  final double width;
  final ValueChanged<int> onChanged;
  final bool loop;

  @override
  State<_CalendarWheel> createState() => _CalendarWheelState();
}

class _CalendarWheelState extends State<_CalendarWheel> {
  late final _controller = FixedExtentScrollController(
    initialItem: widget.initial,
    // The enclosing calendar's saved scroll offset is unrelated to this date.
    keepScrollOffset: false,
  );
  late int _selected = widget.initial;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(int index) {
    final value = widget.loop ? index % widget.labels.length : index;
    if (value == _selected) return;
    HapticFeedback.selectionClick();
    setState(() => _selected = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final children = [
      for (var i = 0; i < widget.labels.length; i++)
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.space4,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: AppMotion.fastFor(context),
                style: TextStyle(
                  fontFamily: context.text.titleMedium?.fontFamily,
                  fontSize: i == _selected ? 22 : 18,
                  fontWeight: i == _selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: i == _selected
                      ? context.colors.onSurface
                      : context.colors.onSurfaceVariant,
                ),
                child: Text(widget.labels[i]),
              ),
            ),
          ),
        ),
    ];
    return SizedBox(
      width: widget.width,
      child: ListWheelScrollView.useDelegate(
        controller: _controller,
        itemExtent:
            AppDimensions.space32 + AppDimensions.space8 + AppDimensions.space4,
        diameterRatio: 1.6,
        perspective: 0.003,
        squeeze: 1.1,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: _changed,
        childDelegate: widget.loop
            ? ListWheelChildLoopingListDelegate(children: children)
            : ListWheelChildListDelegate(children: children),
      ),
    );
  }
}
