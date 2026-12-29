import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/app_calendar.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

enum AppPickerMode { date, time, dateTime }

/// Calendar and/or clock in one dialog. Returns the picked value, or null.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  AppPickerMode mode = AppPickerMode.date,
  bool startOnTime = false,
}) {
  return showDialog<DateTime>(
    context: context,
    animationStyle: AppMotion.sheet(context),
    builder: (_) => _AppDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      mode: mode,
      startOnTime: startOnTime,
    ),
  );
}

/// The same wheels as the calendar header, with no day selection.
Future<DateTime?> showAppMonthYearPicker(
  BuildContext context, {
  required DateTime initialDate,
  required int firstYear,
  required int lastYear,
  int lastMonth = DateTime.december,
  required bool yearOnly,
}) {
  final today = DateTime.now();
  var value = DateTime(initialDate.year, yearOnly ? 1 : initialDate.month);
  return showDialog<DateTime>(
    context: context,
    animationStyle: AppMotion.sheet(context),
    builder: (context) => StatefulBuilder(
      builder: (context, update) => _AppPickerDialog(
        header: Text(
          yearOnly ? context.tr('Select year') : context.tr('Select month'),
          style: context.text.titleMedium,
        ),
        quickActionLabel: yearOnly
            ? context.tr('This year')
            : context.tr('This month'),
        onQuickAction: today.year < firstYear || today.year > lastYear
            ? null
            : () => Navigator.pop(
                context,
                DateTime(today.year, yearOnly ? 1 : today.month),
              ),
        onConfirm: value.isAfter(DateTime(lastYear, lastMonth))
            ? null
            : () => Navigator.pop(context, value),
        body: CalendarWheels(
          month: value,
          firstYear: firstYear,
          lastYear: lastYear,
          yearOnly: yearOnly,
          onChanged: (date) => update(() => value = date),
        ),
      ),
    ),
  );
}

DateTimeRange calendarWeek(DateTime date) {
  final monday = DateUtils.addDaysToDate(date, DateTime.monday - date.weekday);
  return DateTimeRange(start: monday, end: DateUtils.addDaysToDate(monday, 6));
}

String calendarRangeLabel(DateTimeRange range) {
  final full = DateFormat.yMMMd(appLocaleName);
  if (range.start == range.end) return full.format(range.start);
  final first = range.start.year == range.end.year
      ? DateFormat.MMMd(appLocaleName)
      : full;
  return '${first.format(range.start)} – ${full.format(range.end)}';
}

/// Calendar dialog for selecting an inclusive range of dates.
Future<DateTimeRange?> showAppDateRangePicker(
  BuildContext context, {
  required DateTime firstDate,
  required DateTime lastDate,
  DateTimeRange? initialDateRange,
  bool selectWeek = false,
}) {
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  final initial = initialDateRange == null
      ? null
      : DateUtils.datesOnly(initialDateRange);
  assert(!last.isBefore(first));
  assert(
    initial == null ||
        (!initial.start.isBefore(first) && !initial.end.isAfter(last)),
  );

  final today = DateUtils.dateOnly(DateTime.now());
  final initialDay = today.isBefore(first)
      ? first
      : today.isAfter(last)
      ? last
      : today;
  final focus = selectWeek && initial == calendarWeek(today)
      ? today
      : initial?.start ?? initialDay;
  return showDialog<DateTimeRange>(
    context: context,
    animationStyle: AppMotion.sheet(context),
    builder: (_) => _AppDatePickerDialog.range(
      initialDate: focus,
      firstDate: first,
      lastDate: last,
      initialDateRange: initial,
      selectWeek: selectWeek,
    ),
  );
}

String _p2(int v) => v.toString().padLeft(2, '0');
String _dateText(DateTime date) => isChinese
    ? DateFormat.yMd(appLocaleName).format(date)
    : '${_p2(date.day)}/${_p2(date.month)}/${date.year}';

enum _DateSelection { single, range, week }

class _AppDatePickerDialog extends ConsumerStatefulWidget {
  final DateTime initialDate, firstDate, lastDate;
  final AppPickerMode mode;
  final bool startOnTime;
  final DateTimeRange? initialDateRange;
  final _DateSelection selection;

  bool get selectWeek => selection == _DateSelection.week;

  const _AppDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.mode,
    required this.startOnTime,
  }) : selection = _DateSelection.single,
       initialDateRange = null;

  const _AppDatePickerDialog.range({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.initialDateRange,
    required bool selectWeek,
  }) : selection = selectWeek ? _DateSelection.week : _DateSelection.range,
       mode = AppPickerMode.date,
       startOnTime = false;

  @override
  ConsumerState<_AppDatePickerDialog> createState() =>
      _AppDatePickerDialogState();
}

class _AppDatePickerDialogState extends ConsumerState<_AppDatePickerDialog> {
  late DateTime _value = widget.initialDate;
  late DateTimeRange? _range = widget.initialDateRange;
  DateTime? _pendingStart;

  bool get _selectingRange => widget.selection != _DateSelection.single;

  late DateTime _calendarMonth = DateUtils.addMonthsToMonthDate(
    widget.initialDate,
    0,
  );
  late int _tab = (widget.mode == AppPickerMode.dateTime && widget.startOnTime)
      ? 1
      : 0;

  bool get _onTime =>
      widget.mode == AppPickerMode.time ||
      (widget.mode == AppPickerMode.dateTime && _tab == 1);

  bool get _todayAllowed {
    final today = DateUtils.dateOnly(DateTime.now());
    return !today.isBefore(widget.firstDate) && !today.isAfter(widget.lastDate);
  }

  String get _selectionLabel {
    final range = _range;
    if (range != null) {
      if (widget.selectWeek) return calendarRangeLabel(range);
      final start = _dateText(range.start);
      return range.start == range.end
          ? start
          : '$start – ${_dateText(range.end)}';
    }
    return _pendingStart == null
        ? tr('Select start date')
        : tr('Select end date');
  }

  Duration get _tabDuration => AppMotion.transitionFor(context);
  static const _tabCurve = Curves.easeOutCubic;

  void _setTime(int h, int m) => setState(
    () => _value = DateTime(_value.year, _value.month, _value.day, h, m),
  );

  void _setDate(DateTime date) {
    setState(() {
      final start = _pendingStart;
      switch (widget.selection) {
        case _DateSelection.single:
          _value = DateTime(
            date.year,
            date.month,
            date.day,
            _value.hour,
            _value.minute,
          );
        case _DateSelection.week:
          _range = calendarWeek(date);
        case _DateSelection.range:
          if (start == null) {
            _pendingStart = date;
            _range = null;
          } else {
            _range = date.isBefore(start)
                ? DateTimeRange(start: date, end: start)
                : DateTimeRange(start: start, end: date);
            _pendingStart = null;
          }
      }
    });
  }

  void _todayOrNow() {
    final n = DateTime.now();
    if (_selectingRange) {
      final today = DateUtils.dateOnly(n);
      Navigator.pop(
        context,
        widget.selectWeek
            ? calendarWeek(today)
            : DateTimeRange(start: today, end: today),
      );
      return;
    }
    Navigator.pop(
      context,
      _onTime
          ? DateTime(_value.year, _value.month, _value.day, n.hour, n.minute)
          : DateTime(n.year, n.month, n.day, _value.hour, _value.minute),
    );
  }

  // ── tabs ─────────────────────────────────────────────────────────────

  Widget _tabs() => FormTypeTabs(
    labels: {
      0: _dateText(_value),
      1: ref.watch(timeFormatProvider).format(_value),
    },
    icons: const {
      0: PhosphorIconsBold.calendarBlank,
      1: PhosphorIconsBold.clock,
    },
    selected: _tab,
    singleLine: true,
    overlayColor: Pressable.focusOverlay(context.theme.focusColor),
    onSelected: (tab) {
      HapticFeedback.selectionClick();
      setState(() => _tab = tab);
    },
  );

  Widget _page(int i, Widget child) => AnimatedSlide(
    duration: _tabDuration,
    curve: _tabCurve,
    offset: _tab == i ? Offset.zero : Offset(i == 0 ? -0.08 : 0.08, 0),
    child: AnimatedOpacity(
      duration: _tabDuration,
      curve: _tabCurve,
      opacity: _tab == i ? 1 : 0,
      child: IgnorePointer(ignoring: _tab != i, child: child),
    ),
  );

  // ── pages ────────────────────────────────────────────────────────────

  Widget _calendar() => AppCalendar(
    month: _calendarMonth,
    selectedDate: _selectingRange ? _pendingStart : _value,
    selectedRange: _range,
    showAdjacentDays: widget.selectWeek,
    firstDate: widget.firstDate,
    lastDate: widget.lastDate,
    onMonthChanged: (month) => setState(() => _calendarMonth = month),
    onDateSelected: _setDate,
  );

  Widget _body() {
    if (widget.mode == AppPickerMode.date) return _calendar();
    final format = ref.watch(timeFormatProvider);
    final time = Center(
      child: _TimePage(
        key: ValueKey(format),
        use12Hour: format == AppTimeFormat.hour12,
        hour: _value.hour,
        minute: _value.minute,
        onChanged: _setTime,
      ),
    );
    if (widget.mode == AppPickerMode.time) return time;
    // Stack keeps the calendar's height while the pages cross-fade and slide.
    return Stack(
      alignment: Alignment.center,
      children: [_page(0, _calendar()), _page(1, time)],
    );
  }

  Widget _rangeHeader() => Semantics(
    liveRegion: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppDimensions.space4,
      children: [
        Text(
          _selectionLabel,
          style: context.text.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (widget.selectWeek)
          Text(
            tr('Tap any day to select its week.'),
            style: context.text.bodyMedium,
            textAlign: TextAlign.center,
          ),
      ],
    ),
  );

  void _confirm() {
    if (_selectingRange) {
      Navigator.pop(context, _range);
    } else {
      Navigator.pop(context, _value);
    }
  }

  @override
  Widget build(BuildContext context) => _AppPickerDialog(
    header: _selectingRange
        ? _rangeHeader()
        : widget.mode == AppPickerMode.dateTime
        ? _tabs()
        : null,
    quickActionLabel: _onTime
        ? context.tr('Now')
        : widget.selectWeek
        ? context.tr('This week')
        : context.tr('Today'),
    onQuickAction: _onTime || _todayAllowed ? _todayOrNow : null,
    onConfirm: _selectingRange && _range == null ? null : _confirm,
    body: _body(),
  );
}

class _AppPickerDialog extends StatelessWidget {
  const _AppPickerDialog({
    this.header,
    required this.quickActionLabel,
    required this.onQuickAction,
    required this.onConfirm,
    required this.body,
  });

  final Widget? header;
  final String quickActionLabel;
  final VoidCallback? onQuickAction, onConfirm;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    const rowPadding = AppDimensions.formHorizontalPadding;
    final actionStyle = const ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size.square(AppDimensions.touchTarget),
      ),
      padding: WidgetStatePropertyAll(EdgeInsets.all(AppDimensions.space8)),
    ).copyWith(overlayColor: Pressable.focusOverlay(context.theme.focusColor));

    return Dialog(
      insetPadding: AppDimensions.formHorizontalPadding,
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.cardRadius,
        side: AppSurface.edge(context.colors),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.space16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (header case final header?) ...[
                Padding(padding: rowPadding, child: header),
                const SizedBox(height: AppDimensions.space8),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space8,
                ),
                child: body,
              ),
              const SizedBox(height: AppDimensions.space8),
              Padding(
                padding: rowPadding,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: AppDimensions.space8,
                    children: [
                      TextButton(
                        onPressed: onQuickAction,
                        style: AppTheme.contextualAction(
                          context,
                        ).merge(actionStyle),
                        child: Text(quickActionLabel),
                      ),
                      Wrap(
                        spacing: AppDimensions.space8,
                        runSpacing: AppDimensions.space8,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            style: actionStyle,
                            child: Text(context.tr('Cancel')),
                          ),
                          FilledButton(
                            onPressed: onConfirm,
                            style: actionStyle,
                            child: Text(context.tr('OK')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ time page ═════════════════════════

class _TimePage extends StatefulWidget {
  final bool use12Hour;
  final int hour, minute;
  final void Function(int hour, int minute) onChanged;
  const _TimePage({
    super.key,
    required this.use12Hour,
    required this.hour,
    required this.minute,
    required this.onChanged,
  });

  @override
  State<_TimePage> createState() => _TimePageState();
}

class _TimePageState extends State<_TimePage> {
  static const double _itemExtent = 44;
  static const double _height = 220;

  late final FixedExtentScrollController _hc = FixedExtentScrollController(
    initialItem: widget.use12Hour ? widget.hour % 12 : widget.hour,
  );
  late final FixedExtentScrollController _mc = FixedExtentScrollController(
    initialItem: widget.minute,
  );

  late int _h = widget.hour;
  late int _m = widget.minute;

  @override
  void dispose() {
    _hc.dispose();
    _mc.dispose();
    super.dispose();
  }

  void _hourChanged(int index) {
    final v = widget.use12Hour ? index % 12 + (_h ~/ 12) * 12 : index % 24;
    _setHour(v);
  }

  void _setHour(int v) {
    if (v == _h) return;
    HapticFeedback.selectionClick();
    setState(() => _h = v);
    widget.onChanged(_h, _m);
  }

  void _minuteChanged(int index) {
    final v = index % 60;
    if (v == _m) return;
    HapticFeedback.selectionClick();
    setState(() => _m = v);
    widget.onChanged(_h, _m);
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required int selected,
    required ValueChanged<int> onChanged,
    String Function(int) label = _p2,
  }) {
    return Flexible(
      child: SizedBox(
        width: 84,
        height: _height,
        child: ListWheelScrollView.useDelegate(
          controller: controller,
          itemExtent: _itemExtent,
          diameterRatio: 1.6,
          perspective: 0.003,
          squeeze: 1.1,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: onChanged,
          childDelegate: ListWheelChildLoopingListDelegate(
            children: [
              for (var i = 0; i < count; i++)
                Center(
                  child: AnimatedDefaultTextStyle(
                    duration: AppMotion.fastFor(context),
                    style: context.text.headlineMedium!.copyWith(
                      fontSize: i == selected ? 30 : 24,
                      fontWeight: i == selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: i == selected
                          ? context.colors.onSurface
                          : context.colors.onSurfaceVariant,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label(i)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _periodButton(DayPeriod period) {
    final selected = _h ~/ 12 == period.index;
    return Semantics(
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          fixedSize: const Size(
            AppDimensions.controlHeight,
            AppDimensions.touchTarget,
          ),
          padding: const EdgeInsets.all(AppDimensions.space8),
          backgroundColor: selected
              ? context.colors.primaryContainer
              : context.controlColor,
          foregroundColor: selected
              ? context.colors.onPrimaryContainer
              : context.colors.onSurfaceVariant,
        ).copyWith(backgroundBuilder: context.glass?.buttonLayer()),
        onPressed: () => _setHour(_h % 12 + period.index * 12),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            period == DayPeriod.am
                ? MaterialLocalizations.of(context).anteMeridiemAbbreviation
                : MaterialLocalizations.of(context).postMeridiemAbbreviation,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.space16,
        AppDimensions.space8,
        AppDimensions.space16,
        AppDimensions.space16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                IgnorePointer(
                  child: Container(
                    height: _itemExtent,
                    decoration: BoxDecoration(
                      color: context.colors.secondaryContainer,
                      borderRadius: AppDimensions.controlRadius,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _wheel(
                      controller: _hc,
                      count: widget.use12Hour ? 12 : 24,
                      selected: widget.use12Hour ? _h % 12 : _h,
                      label: widget.use12Hour
                          ? (i) => i == 0 ? '12' : '$i'
                          : _p2,
                      onChanged: _hourChanged,
                    ),
                    Text(
                      ':',
                      style: context.text.headlineMedium?.copyWith(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: context.colors.onSurface,
                      ),
                    ),
                    _wheel(
                      controller: _mc,
                      count: 60,
                      selected: _m,
                      onChanged: _minuteChanged,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.use12Hour) ...[
            const SizedBox(width: AppDimensions.space8),
            Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppDimensions.space4,
              children: [
                _periodButton(DayPeriod.am),
                _periodButton(DayPeriod.pm),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
