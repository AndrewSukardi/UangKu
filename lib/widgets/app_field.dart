import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/number_pad.dart';

export 'package:UangKu/widgets/app_date_picker.dart' show AppPickerMode;

/// What kind of value the field collects.
enum AppFieldType { text, number, decimal, currency, date, search }

/// One reusable labeled input for every form in the app.
///
/// Pick the kind with a named constructor:
///
///   AppField.text(...)      free text            -> TextEditingController
///   AppField.search(...)    search input         -> TextEditingController
///   AppField.number(...)    digits only          -> TextEditingController
///   AppField.currency(...)  1.000.000 + "Rp"     -> AmountEntryController
///   AppField.date(...)      tap to pick a date   -> `ValueNotifier<DateTime?>`
///
/// All of them share the same look:
///   • label above the field, with a red "*" when [isRequired]
///   • error text (or helper text) under the field, flush with the label
///   • red border while invalid; errors only show after the user interacts
class AppField extends StatefulWidget {
  final AppFieldType type;
  final String label;
  final bool isRequired;
  final String? hint;
  final String? helper;

  /// Extra rules on top of the automatic "is required" check.
  /// Receives the text currently shown in the field.
  final String? Function(String?)? validator;

  // text / number
  final TextEditingController? controller;
  final Widget? suffixIcon;
  final bool autofocus;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;
  final AmountEntryController? amountPad;
  final String? prefixText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  // currency
  final Color? accentColor;
  final String currencySymbol;

  // date
  final ValueNotifier<DateTime?>? date;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String format;

  final VoidCallback? onClose;

  const AppField._({
    super.key,
    required this.type,
    required this.label,
    this.isRequired = false,
    this.hint,
    this.helper,
    this.validator,
    this.controller,
    this.suffixIcon,
    this.autofocus = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.amountPad,
    this.prefixText,
    this.onChanged,
    this.onSubmitted,
    this.accentColor,
    this.currencySymbol = 'Rp',
    this.date,
    this.firstDate,
    this.lastDate,
    this.format = 'dd/MM/yyyy',
    this.onClose,
  }) : assert(
         type != AppFieldType.number ||
             (controller != null) != (amountPad != null),
       );

  /// Free text (names, notes...).
  const AppField.text({
    Key? key,
    required String label,
    required TextEditingController controller,
    ValueChanged<String>? onChanged,
    bool isRequired = false,
    String? hint,
    Widget? suffixIcon,
    bool autofocus = false,
    String? helper,
    String? Function(String?)? validator,
    int? maxLength,
    int? maxLines = 1,
    int? minLines,
    TextInputAction textInputAction = TextInputAction.next,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextInputType? keyboardType,
    VoidCallback? onClose,
  }) : this._(
         key: key,
         type: AppFieldType.text,
         onChanged: onChanged,
         label: label,
         controller: controller,
         isRequired: isRequired,
         hint: hint,
         suffixIcon: suffixIcon,
         autofocus: autofocus,
         helper: helper,
         validator: validator,
         maxLength: maxLength,
         maxLines: maxLines,
         minLines: minLines,
         textInputAction: textInputAction,
         textCapitalization: textCapitalization,
         keyboardType: keyboardType,
         onClose: onClose,
       );

  /// Search input with the same styling as a text field.
  const AppField.search({
    Key? key,
    TextEditingController? controller,
    required String hint,
    required ValueChanged<String> onChanged,
    ValueChanged<String>? onSubmitted,
  }) : this._(
         key: key,
         type: AppFieldType.search,
         label: '',
         controller: controller,
         hint: hint,
         textInputAction: TextInputAction.search,
         onChanged: onChanged,
         onSubmitted: onSubmitted,
       );

  /// Use [controller] for digit entry or [amountPad] for the shared keypad.
  const AppField.number({
    Key? key,
    required String label,
    TextEditingController? controller,
    AmountEntryController? amountPad,
    String? prefixText,
    bool isRequired = false,
    String? hint,
    String? helper,
    String? Function(String?)? validator,
    int? maxLength,
    TextInputAction textInputAction = TextInputAction.next,
    VoidCallback? onClose,
  }) : this._(
         key: key,
         type: AppFieldType.number,
         label: label,
         controller: controller,
         amountPad: amountPad,
         prefixText: prefixText,
         isRequired: isRequired,
         hint: hint,
         helper: helper,
         validator: validator,
         maxLength: maxLength,
         textInputAction: textInputAction,
         onClose: onClose,
       );

  const AppField.decimal({
    Key? key,
    required String label,
    required TextEditingController controller,
    bool isRequired = false,
    String? hint,
    String? helper,
    String? Function(String?)? validator,
    int? maxLength,
    TextInputAction textInputAction = TextInputAction.next,
  }) : this._(
         key: key,
         type: AppFieldType.decimal,
         label: label,
         controller: controller,
         isRequired: isRequired,
         hint: hint,
         helper: helper,
         validator: validator,
         maxLength: maxLength,
         textInputAction: textInputAction,
       );

  /// Money entry uses the shared pad for grouping and fractional precision.
  /// Use [validator] to require a positive amount.
  const AppField.currency({
    Key? key,
    required String label,
    required AmountEntryController amountPad,
    bool isRequired = false,
    String hint = '0',
    String? helper,
    String? Function(String?)? validator,
    Color? accentColor,
    String currencySymbol = 'Rp',
    TextInputAction textInputAction = TextInputAction.next,
    VoidCallback? onClose,
  }) : this._(
         key: key,
         type: AppFieldType.currency,
         label: label,
         amountPad: amountPad,
         isRequired: isRequired,
         hint: hint,
         helper: helper,
         validator: validator,
         accentColor: accentColor,
         currencySymbol: currencySymbol,
         textInputAction: textInputAction,
         onClose: onClose,
       );

  /// Tap to open the date picker. Optional dates get a clear button.
  const AppField.date({
    Key? key,
    required String label,
    required ValueNotifier<DateTime?> date,
    bool isRequired = false,
    String? hint,
    String? helper,
    String? Function(String?)? validator,
    DateTime? firstDate,
    DateTime? lastDate,
    String format = 'dd/MM/yyyy',
  }) : this._(
         key: key,
         type: AppFieldType.date,
         label: label,
         date: date,
         isRequired: isRequired,
         hint: hint,
         helper: helper,
         validator: validator,
         firstDate: firstDate,
         lastDate: lastDate,
         format: format,
       );

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  late _FormatSpec _spec = _FormatSpec.parse(widget.format);
  String _formatDate(DateTime? v) => v == null ? '' : _spec.full(v);

  var _fieldKey = GlobalKey<FormFieldState<String>>();

  late TextEditingController _controller;
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    _attachController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.type == AppFieldType.date && _spec.hasTime) {
      _updateDateFormat();
    }
  }

  void _updateDateFormat() {
    final format = MediaQuery.alwaysUse24HourFormatOf(context)
        ? AppTimeFormat.hour24
        : AppTimeFormat.hour12;
    _spec = _FormatSpec.parse(widget.format, format);
    _syncFromDate();
  }

  void _attachController() {
    _ownsController = false;
    if (widget.amountPad case final pad?) {
      _ownsController = true;
      _controller = TextEditingController(text: pad.displayText);
      pad.addListener(_syncFromPad);
      return;
    }
    switch (widget.type) {
      case AppFieldType.text:
        _controller = widget.controller!;
        _controller.addListener(_syncFromText);
      case AppFieldType.search:
        _ownsController = widget.controller == null;
        _controller = widget.controller ?? TextEditingController();
      case AppFieldType.currency:
      case AppFieldType.number:
      case AppFieldType.decimal:
        _controller = widget.controller!;
      case AppFieldType.date:
        _ownsController = true;
        _controller = TextEditingController(
          text: _formatDate(widget.date!.value),
        );
        widget.date!.addListener(_syncFromDate);
    }
  }

  @override
  void didUpdateWidget(AppField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.amountPad != widget.amountPad ||
        oldWidget.controller != widget.controller ||
        oldWidget.date != widget.date) {
      _detachController(oldWidget);
      _fieldKey = GlobalKey<FormFieldState<String>>();
      _attachController();
    }
    if (widget.type == AppFieldType.date &&
        (oldWidget.type != widget.type || oldWidget.format != widget.format)) {
      _updateDateFormat();
    }
  }

  @override
  void dispose() {
    _detachController(widget);
    super.dispose();
  }

  void _detachController(AppField field) {
    field.amountPad?.removeListener(_syncFromPad);
    if (field.type == AppFieldType.text) {
      _controller.removeListener(_syncFromText);
    }
    if (field.type == AppFieldType.date) {
      field.date!.removeListener(_syncFromDate);
    }
    if (_ownsController) _controller.dispose();
  }

  // ── value <-> text ───────────────────────────────────────────────────

  void _syncFromPad() {
    final value = widget.amountPad!.displayText;
    if (_controller.text == value) return;
    _controller.text = value;
    _fieldKey.currentState?.didChange(value);
  }

  void _syncFromText() {
    final field = _fieldKey.currentState;
    if (field != null && field.value != _controller.text) {
      field.didChange(_controller.text);
    }
  }

  void _openAmountPad(AmountEntryController pad) {
    pad.open(field: _fieldKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !pad.isOpen) return;
      pad.ensureFieldVisible();
    });
  }

  void _syncFromDate() {
    final text = _formatDate(widget.date!.value);
    if (_controller.text == text) return;
    _controller.text = text;
    _fieldKey.currentState?.didChange(text);
  }

  void _onChanged(String text, FormFieldState<String> state) {
    if (state.value != text) state.didChange(text);
    widget.onChanged?.call(text);
  }

  Future<void> _pickDate({bool time = false}) async {
    FocusScope.of(context).unfocus();
    final first = widget.firstDate ?? DateTime(1900);
    final last = widget.lastDate ?? DateTime(2100);
    var initial = widget.date!.value ?? DateTime.now();
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;

    final picked = await showAppDatePicker(
      context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      mode: _spec.mode,
      startOnTime: time,
    );
    if (picked != null) widget.date!.value = picked;
  }

  // ── validation ───────────────────────────────────────────────────────

  /// "STATEMENT DATE (TANGGAL CETAK)" -> "Statement date"
  String get _humanLabel {
    final base = widget.label
        .replaceAll(RegExp(r'\s*\(.*?\)'), '')
        .trim()
        .toLowerCase();
    if (base.isEmpty) return tr('This field');
    return base[0].toUpperCase() + base.substring(1);
  }

  String? _validate(String? _) {
    final value = _controller.text;
    // Currency can legitimately be 0, so it has no automatic empty check.
    if (widget.isRequired &&
        widget.type != AppFieldType.currency &&
        value.trim().isEmpty) {
      return tr('{0} is required', [_humanLabel]);
    }
    return widget.validator?.call(value);
  }

  // ── input config per type ────────────────────────────────────────────

  TextInputType? get _keyboardType =>
      widget.keyboardType ??
      switch (widget.type) {
        AppFieldType.text || AppFieldType.search =>
          (widget.maxLines == null || widget.maxLines! > 1)
              ? TextInputType.multiline
              : TextInputType.text,
        AppFieldType.number => TextInputType.number,
        AppFieldType.currency => TextInputType.none,
        AppFieldType.date => null,
        AppFieldType.decimal => const TextInputType.numberWithOptions(
          decimal: true,
        ),
      };

  List<TextInputFormatter>? get _formatters => switch (widget.type) {
    AppFieldType.number => [FilteringTextInputFormatter.digitsOnly],
    AppFieldType.decimal => [
      FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}([.,]\d{0,2})?')),
    ],
    _ => null,
  };

  Widget _dateTimeRow(BuildContext context) {
    final v = widget.date!.value;
    final spec = _spec;
    final gray = context.colors.onSurfaceVariant;
    final style = context.text.bodyLarge!.copyWith(fontWeight: FontWeight.w500);

    Widget piece(String s) => s.isEmpty
        ? const SizedBox.shrink()
        : Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space16,
              ),
              child: Text(
                s,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          );

    return Pressable.feedback(
      child: InkWell(
        onTap: () => _pickDate(),
        overlayColor: Pressable.focusOverlay(context.theme.focusColor),
        splashFactory: NoSplash.splashFactory,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space16,
          ),
          child: Row(
            children: [
              Expanded(
                child: v == null
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppDimensions.space16,
                        ),
                        child: Text(
                          widget.hint ?? context.tr('Select date'),
                          style: style.copyWith(color: gray),
                        ),
                      )
                    : Row(
                        children: [
                          piece(spec.beforeText(v)),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _pickDate(time: true),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppDimensions.space16,
                                horizontal: AppDimensions.space8,
                              ),
                              child: Text(spec.timeText(v), style: style),
                            ),
                          ),
                          piece(spec.afterText(v)),
                        ],
                      ),
              ),
              Icon(
                PhosphorIconsBold.calendarBlank,
                size: AppDimensions.iconSize,
                color: gray,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final pad = widget.amountPad;
    final readOnly = widget.type == AppFieldType.date || pad != null;
    final isCurrency = widget.type == AppFieldType.currency;
    final isDate = widget.type == AppFieldType.date;
    final isDateTime = isDate && _spec.mode == AppPickerMode.dateTime;
    final isSearch = widget.type == AppFieldType.search;
    final accent = widget.accentColor ?? context.colors.onSurface;
    final gray = context.colors.onSurfaceVariant;

    final inputTheme = context.theme.inputDecorationTheme;

    final field = FormField<String>(
      key: _fieldKey,
      initialValue: _controller.text,
      validator: _validate,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (state) {
        final hasError = state.hasError;
        final hasValue = _controller.text.isNotEmpty;

        final surface = FormFieldSurface(
          search: isSearch,
          border: isDateTime && hasError
              ? Border.all(color: context.extra.error.foreground)
              : null,
          child: isDateTime
              ? _dateTimeRow(context)
              : TextField(
                  controller: _controller,
                  autofocus: widget.autofocus,
                  readOnly: readOnly,
                  showCursor: readOnly ? false : null,
                  enableInteractiveSelection: readOnly ? false : null,
                  onTap: pad != null
                      ? () => _openAmountPad(pad)
                      : isDate
                      ? _pickDate
                      : null,
                  onChanged: (text) => _onChanged(text, state),
                  onSubmitted: widget.onSubmitted,
                  keyboardType: pad == null
                      ? _keyboardType
                      : TextInputType.none,
                  inputFormatters: _formatters,
                  maxLength: widget.maxLength,
                  maxLines: widget.maxLines,
                  minLines: widget.minLines,
                  textInputAction: widget.textInputAction,
                  textCapitalization: widget.textCapitalization,
                  style: isCurrency
                      ? context.text.titleSmall?.copyWith(
                          color: accent,
                          fontFeatures: AppTypography.tabularFigures,
                        )
                      : isSearch
                      ? context.text.bodyMedium
                      : context.text.bodyLarge,
                  decoration: InputDecoration(
                    constraints: isSearch
                        ? const BoxConstraints(
                            minHeight: AppDimensions.touchTarget,
                          )
                        : null,
                    hintStyle: isSearch
                        ? context.text.bodyMedium?.copyWith(color: gray)
                        : null,
                    filled: false,
                    hoverColor: isDate ? Colors.transparent : null,
                    hintText:
                        widget.hint ??
                        switch (widget.type) {
                          AppFieldType.date => context.tr('Select date'),
                          AppFieldType.text => context.tr('Enter {0}', [
                            widget.label.toLowerCase(),
                          ]),
                          AppFieldType.search => null,
                          _ => '0',
                        },
                    counterText: '',
                    prefixText: widget.prefixText,
                    prefixStyle: widget.prefixText == null
                        ? null
                        : currencyPrefixStyle(context),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: AppDimensions.space16,
                      vertical: isSearch
                          ? AppDimensions.space8 + AppDimensions.space4
                          : AppDimensions.space16,
                    ),
                    prefixIcon: isCurrency
                        ? Padding(
                            padding: const EdgeInsets.only(
                              left: AppDimensions.space16,
                              right: AppDimensions.space8,
                            ),
                            child: Center(
                              widthFactor: 1,
                              heightFactor: 1,
                              child: Text(
                                widget.currencySymbol,
                                style: currencyPrefixStyle(context),
                              ),
                            ),
                          )
                        : isSearch
                        ? Padding(
                            padding: const EdgeInsets.only(
                              left: AppDimensions.space16,
                              right: AppDimensions.space8,
                            ),
                            child: Icon(
                              PhosphorIconsBold.magnifyingGlass,
                              size: AppDimensions.iconSize,
                              color: gray,
                            ),
                          )
                        : null,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                    suffixIcon: pad != null
                        ? Icon(PhosphorIconsRegular.keyboard, color: gray)
                        : isDate
                        ? Padding(
                            padding: const EdgeInsets.only(
                              right: AppDimensions.space8,
                            ),
                            child: (hasValue && !widget.isRequired)
                                ? IconButton(
                                    onPressed: () => widget.date!.value = null,
                                    style: ButtonStyle(
                                      overlayColor: Pressable.focusOverlay(
                                        context.theme.focusColor,
                                      ),
                                    ),
                                    icon: Icon(
                                      PhosphorIconsBold.x,
                                      size: AppDimensions.iconSize,
                                      color: gray,
                                    ),
                                  )
                                : Icon(
                                    PhosphorIconsBold.calendarBlank,
                                    size: AppDimensions.iconSize,
                                    color: gray,
                                  ),
                          )
                        : isSearch && hasValue
                        ? IconButton(
                            tooltip: context.tr('Clear search'),
                            onPressed: () {
                              _controller.clear();
                              _onChanged('', state);
                            },
                            icon: Icon(
                              PhosphorIconsBold.x,
                              size: AppDimensions.iconSize,
                              color: gray,
                            ),
                          )
                        : widget.suffixIcon,
                    enabledBorder: hasError
                        ? inputTheme.errorBorder
                        : FormFieldSurface.restingBorder,
                    focusedBorder: hasError
                        ? inputTheme.focusedErrorBorder
                        : null,
                  ),
                ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isSearch)
              FormFieldHeader(
                label: widget.label,
                isRequired: widget.isRequired,
                onClose: widget.onClose,
              ),
            isDate && !isDateTime
                ? Pressable.feedback(child: surface)
                : surface,

            // Error replaces the helper text while the field is invalid.
            if (hasError) ...[
              const SizedBox(height: AppDimensions.space8),

              Row(
                children: [
                  Icon(
                    PhosphorIconsRegular.warningCircle,
                    color: context.extra.error.foreground,
                    size: AppDimensions.iconSize,
                  ),
                  const SizedBox(width: AppDimensions.space8),
                  Flexible(
                    child: Text(state.errorText!, style: inputTheme.errorStyle),
                  ),
                ],
              ),
            ] else if (widget.helper != null && !hasValue) ...[
              const SizedBox(height: AppDimensions.space8),
              Text(
                widget.helper!,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        );
      },
    );
    return pad == null
        ? field
        : TapRegion(
            groupId: pad,
            onTapUpOutside: (_) {
              if (pad.isOpen) pad.done();
            },
            child: field,
          );
  }
}

class _FormatSpec {
  final String pattern, before, time, after;
  final bool hasDate;
  const _FormatSpec(
    this.pattern,
    this.before,
    this.time,
    this.after,
    this.hasDate,
  );

  bool get hasTime => time.isNotEmpty;

  AppPickerMode get mode => hasTime && hasDate
      ? AppPickerMode.dateTime
      : hasTime
      ? AppPickerMode.time
      : AppPickerMode.date;

  static const _timeChars = 'HhKkmsSa';
  static const _dateChars = 'dMLyEcQG';

  factory _FormatSpec.parse(String p, [AppTimeFormat? format]) {
    var inQuote = false;
    var first = -1, last = -1;
    var hasDate = false;
    for (var i = 0; i < p.length; i++) {
      final c = p[i];
      if (c == "'") {
        inQuote = !inQuote;
        continue;
      }
      if (inQuote) continue;
      if (_timeChars.contains(c)) {
        if (first < 0) first = i;
        last = i;
      } else if (_dateChars.contains(c)) {
        hasDate = true;
      }
    }
    if (first < 0) return _FormatSpec(p, p, '', '', hasDate);
    final before = p.substring(0, first);
    final after = p.substring(last + 1);
    var time = p.substring(first, last + 1);
    // Keep custom separators, minutes and optional seconds in date fields.
    if (format != null && time.contains(RegExp('[HhKk]'))) {
      time = time
          .replaceAll(
            RegExp('[HhKk]+'),
            format == AppTimeFormat.hour24 ? 'HH' : 'h',
          )
          .replaceAll('a', '')
          .trim();
      if (format == AppTimeFormat.hour12) time = '$time a';
    }
    return _FormatSpec('$before$time$after', before, time, after, hasDate);
  }

  String _fmt(String piece, DateTime v) =>
      piece.isEmpty ? '' : DateFormat(piece, appLocaleName).format(v);

  String full(DateTime v) => _fmt(pattern, v);
  String beforeText(DateTime v) => _fmt(before, v);
  String timeText(DateTime v) => _fmt(time, v);
  String afterText(DateTime v) => _fmt(after, v);
}
