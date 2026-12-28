import 'package:UangKu/l10n/app_language.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/form_field_surface.dart';

/// Builds and evaluates calculator expressions such as `1000+500*2`.
class ExpressionMath {
  ExpressionMath._();

  static const _opChars = r'[+\-*/]';

  static bool hasOperator(String s) => RegExp(_opChars).hasMatch(s);

  static bool _endsWithOperator(String s) => RegExp('$_opChars\$').hasMatch(s);

  static String _displaySymbol(String op) {
    switch (op) {
      case '*':
        return '×';
      case '/':
        return '÷';
      default:
        return op;
    }
  }

  static List<_Token> _tokens(String core) {
    final tokens = <_Token>[];
    for (final m in RegExp('($_opChars?)(\\d+)').allMatches(core)) {
      final op = m.group(1);
      tokens.add(_Token(op == null || op.isEmpty ? '+' : op, m.group(2)!));
    }
    return tokens;
  }

  /// Left-to-right, but × and ÷ bind tighter than + and -, same as any
  /// standard calculator (e.g. 10 + 20 × 2 = 50).
  static double _computeTotal(List<_Token> tokens) {
    if (tokens.isEmpty) return 0;
    double total = 0;
    double currentTerm = double.tryParse(tokens.first.digits) ?? 0;
    String pendingSign = '+';
    for (var i = 1; i < tokens.length; i++) {
      final t = tokens[i];
      final v = double.tryParse(t.digits) ?? 0;
      switch (t.op) {
        case '*':
          currentTerm *= v;
          break;
        case '/':
          if (v != 0) currentTerm /= v;
          break;
        case '+':
        case '-':
          total += pendingSign == '-' ? -currentTerm : currentTerm;
          pendingSign = t.op;
          currentTerm = v;
          break;
      }
    }
    total += pendingSign == '-' ? -currentTerm : currentTerm;
    return total;
  }

  /// digits + operators only, no leading operator, no doubled operators
  /// (keeps the last one, so "+*" becomes "*").
  static String sanitize(String input) {
    var s = input.replaceAll(RegExp(r'[^0-9+\-*/]'), '');
    s = s.replaceAllMapped(
      RegExp('($_opChars){2,}'),
      (m) => m.group(0)!.substring(m.group(0)!.length - 1),
    );
    s = s.replaceFirst(RegExp('^$_opChars'), '');

    // Strip leading zeros from every number: "00" -> "0", "05" -> "5",
    // "1000+007" -> "1000+7". Numbers like "100" are untouched.
    s = s.replaceAllMapped(RegExp(r'(^|[+\-*/])0+(?=\d)'), (m) => m.group(1)!);
    return s;
  }

  /// The evaluated total of a sanitized expression, ignoring a trailing
  /// operator (e.g. "500+" evaluates the same as "500").
  static int total(String sanitized) {
    final core = _endsWithOperator(sanitized)
        ? sanitized.substring(0, sanitized.length - 1)
        : sanitized;
    return _computeTotal(_tokens(core)).round();
  }

  static String prettyExpression(String sanitized, NumberFormat formatter) {
    if (sanitized.isEmpty) return '';
    final endsWithOp = _endsWithOperator(sanitized);
    final core = endsWithOp
        ? sanitized.substring(0, sanitized.length - 1)
        : sanitized;

    final buffer = StringBuffer();
    final tokens = _tokens(core);
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final formatted = formatter.format(int.tryParse(t.digits) ?? 0);
      if (i == 0) {
        buffer.write(formatted);
      } else {
        buffer.write(' ${_displaySymbol(t.op)} ');
        buffer.write(formatted);
      }
    }
    if (endsWithOp) {
      buffer.write(_displaySymbol(sanitized[sanitized.length - 1]));
    }
    return buffer.toString();
  }

  /// Like [prettyExpression], but any token whose index appears in [marks]
  /// is rendered using that mark's `pretty` text (e.g. "10%") instead of
  /// its literal resolved digits — so a percent term keeps showing
  /// "+ 10%" in the history tape at whatever position it sits, even after
  /// the user keeps adding further terms after it.
  static String _prettyExpressionWithPercentMarks(
    String sanitized,
    NumberFormat formatter,
    Map<int, _PercentMark> marks,
  ) {
    if (sanitized.isEmpty) return '';
    final endsWithOp = _endsWithOperator(sanitized);
    final core = endsWithOp
        ? sanitized.substring(0, sanitized.length - 1)
        : sanitized;

    final tokens = _tokens(core);
    final buffer = StringBuffer();
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final mark = marks[i];
      final formatted =
          mark?.pretty ?? formatter.format(int.tryParse(t.digits) ?? 0);
      if (i == 0) {
        buffer.write(formatted);
      } else {
        buffer.write(' ${_displaySymbol(t.op)} ');
        buffer.write(formatted);
      }
    }
    if (endsWithOp) {
      buffer.write(_displaySymbol(sanitized[sanitized.length - 1]));
    }
    return buffer.toString();
  }

  static int clamp(int v, {int? min, int? max}) {
    if (min != null && v < min) v = min;
    if (max != null && v > max) v = max;
    return v;
  }

  /// Appends "+amount" / "-amount" the way a quick-add chip, or
  /// `NumberInputController.add`/`subtract`, would — composing onto
  /// whatever's already there, same as typing it on the keypad. If nothing's
  /// there yet, it just seeds the field with the plain amount.
  static String appendTerm(String rawExpr, String op, int amount) {
    if (rawExpr.isEmpty) return amount.toString();
    if (RegExp(r'^0+$').hasMatch(rawExpr) && op == '+') {
      return amount.toString();
    }
    return _endsWithOperator(rawExpr)
        ? rawExpr.substring(0, rawExpr.length - 1) + op + amount.toString()
        : rawExpr + op + amount.toString();
  }

  /// Appends an operator key, swapping a trailing operator instead of
  /// stacking a second one on top of it.
  static String withOperator(String rawExpr, String op) {
    if (rawExpr.isEmpty) return rawExpr; // can't lead with an operator
    return _endsWithOperator(rawExpr)
        ? rawExpr.substring(0, rawExpr.length - 1) + op
        : rawExpr + op;
  }

  static String backspace(String rawExpr) =>
      rawExpr.isEmpty ? rawExpr : rawExpr.substring(0, rawExpr.length - 1);

  static String _tokensToRaw(List<_Token> tokens) {
    final buffer = StringBuffer();
    for (var i = 0; i < tokens.length; i++) {
      if (i > 0) buffer.write(tokens[i].op);
      buffer.write(tokens[i].digits);
    }
    return buffer.toString();
  }

  /// The digit-string of every token in [rawExpr], in order — used to
  /// figure out which token index a percent term landed on, and later to
  /// check whether that token's content has since been edited away (e.g.
  /// by backspacing into it).
  static List<String> tokenDigits(String rawExpr) {
    final endsWithOp = _endsWithOperator(rawExpr);
    final core = endsWithOp
        ? rawExpr.substring(0, rawExpr.length - 1)
        : rawExpr;
    return _tokens(core).map((t) => t.digits).toList();
  }

  static String? lastTokenDigits(String rawExpr) {
    final digits = tokenDigits(rawExpr);
    return digits.isEmpty ? null : digits.last;
  }

  /// Same "% of what came before it" math as a physical calculator's %
  /// key: "1000 - 10%" resolves to "1000 - 100" (10% of 1000), which the
  /// normal total()/sanitize() path then evaluates to 900. Returns both
  /// the resolved raw expression (for actual math) and the pieces needed
  /// to redisplay it as "1.000 - 10%" instead of "1.000 - 100" — the
  /// caller decides which to show. Returns null if there's nothing
  /// sensible to apply % to yet (empty, or trailing operator).
  static PercentApplication? computePercent(String rawExpr) {
    if (rawExpr.isEmpty || _endsWithOperator(rawExpr)) return null;
    final tokens = _tokens(rawExpr);
    if (tokens.isEmpty) return null;

    if (tokens.length == 1) {
      // No base yet to take a percentage of — fall back to value/100 so
      // the key still does something reasonable rather than nothing.
      final digits = tokens.first.digits;
      final v = double.tryParse(digits) ?? 0;
      return PercentApplication(
        resolvedRawExpr: (v / 100).round().toString(),
        rawExprBeforeTerm: '',
        op: '',
        percentDigits: digits,
      );
    }

    final last = tokens.last;
    final beforeTokens = tokens.sublist(0, tokens.length - 1);
    final base = _computeTotal(beforeTokens);
    final percentValue = double.tryParse(last.digits) ?? 0;

    final String resolved;
    switch (last.op) {
      case '+':
      case '-':
        final amount = (base * percentValue / 100).round();
        resolved = _tokensToRaw([
          ...beforeTokens,
          _Token(last.op, amount.toString()),
        ]);
        break;
      case '*':
        resolved = (base * percentValue / 100).round().toString();
        break;
      case '/':
        resolved = percentValue == 0
            ? rawExpr
            : (base * 100 / percentValue).round().toString();
        break;
      default:
        resolved = rawExpr;
    }

    return PercentApplication(
      resolvedRawExpr: resolved,
      rawExprBeforeTerm: _tokensToRaw(beforeTokens),
      op: last.op,
      percentDigits: last.digits,
    );
  }
}

class _Token {
  final String op; // '+', '-', '*', '/'
  final String digits;
  _Token(this.op, this.digits);
}

/// A single tracked "this token used to be typed as N%" marker: which
/// literal digits the token resolved to ([expectedDigits], used to detect
/// if the user has since backspaced into and altered it), and what to
/// show instead ([pretty], e.g. "10%").
class _PercentMark {
  final String pretty;
  final String expectedDigits;
  const _PercentMark(this.pretty, this.expectedDigits);
}

/// Result of resolving a % key press: enough info for the caller to both
/// do the real math ([resolvedRawExpr]) and figure out which token to mark
/// for persistent "N%" display ([rawExprBeforeTerm] + [op] + [percentDigits]).
class PercentApplication {
  final String resolvedRawExpr;
  final String rawExprBeforeTerm;
  final String op;
  final String percentDigits;

  const PercentApplication({
    required this.resolvedRawExpr,
    required this.rawExprBeforeTerm,
    required this.op,
    required this.percentDigits,
  });
}

abstract class AmountEntryController extends ChangeNotifier {
  bool _isOpen = false;
  GlobalKey? _field;
  bool get isOpen => _isOpen;

  String get displayText;
  String? get decimalSeparator => null;

  void open({GlobalKey? field}) {
    _field = field;
    if (_isOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _isOpen = true;
    notifyListeners();
  }

  void close() {
    if (!_isOpen) return;
    _field = null;
    _isOpen = false;
    notifyListeners();
  }

  void ensureFieldVisible() {
    final context = _field?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }

  void done() {
    commit();
    close();
  }

  void tapDigit(String digit);
  void tapBackspace();
  void clear();
  void commit() {}
}

class DecimalAmountPadController extends AmountEntryController {
  DecimalAmountPadController(
    this._input,
    this._minorUnit, {
    this.maxDigits = 15,
    this.allowNegative = false,
  }) : _separator = ',' {
    _input.addListener(notifyListeners);
  }

  /// Rates have a length limit independent of either currency's minor unit.
  DecimalAmountPadController.rate(
    this._input, {
    int maxLength = 32,
    this._separator = ',',
  }) : _minorUnit = null,
       maxDigits = maxLength,
       allowNegative = false {
    _input.addListener(notifyListeners);
  }

  final TextEditingController _input;
  final String _separator;
  final int Function()? _minorUnit;
  final int maxDigits;
  final bool allowNegative;
  bool get _negative => _input.text.startsWith('-');
  String get _sign => _negative ? '-' : '';
  String get _unsignedInput => _input.text.substring(_sign.length);

  @override
  String? get decimalSeparator => _minorUnit?.call() == 0 ? null : _separator;

  @override
  String get displayText {
    if (_minorUnit == null) return _input.text;
    final parts = _unsignedInput.split(',');
    final whole = groupAmountDigits(parts.first.isEmpty ? '0' : parts.first);
    final fraction = parts.length == 1 ? '' : ',${parts.last}';
    return '$_sign$whole$fraction';
  }

  void toggleSign() {
    if (allowNegative) {
      _input.text = _negative ? _unsignedInput : '-${_input.text}';
    }
  }

  @override
  void tapDigit(String digit) {
    final text = _unsignedInput;
    final separator = text.indexOf(_separator);
    final minorUnit = _minorUnit?.call();
    if (minorUnit == null && text.length + digit.length > maxDigits) return;
    if (digit == _separator) {
      if (minorUnit != 0 && separator == -1) {
        _input.text = '$_sign${text.isEmpty ? '0' : text}$_separator';
      }
    } else if (separator >= 0) {
      if (minorUnit == null ||
          text.length - separator - 1 + digit.length <= minorUnit) {
        _input.text = '$_sign$text$digit';
      }
    } else {
      final whole = '$text$digit'.replaceFirst(RegExp(r'^0+(?=\d)'), '');
      if (whole.length + (minorUnit ?? 0) <= maxDigits) {
        _input.text = '$_sign$whole';
      }
    }
  }

  @override
  void tapBackspace() {
    final text = _input.text;
    if (text.isNotEmpty) _input.text = text.substring(0, text.length - 1);
  }

  @override
  void clear() => _input.clear();

  @override
  void commit() {
    if (_input.text.endsWith(_separator)) tapBackspace();
  }

  @override
  void dispose() {
    _input.removeListener(notifyListeners);
    super.dispose();
  }
}

/// A decimal keypad that keeps the form's amount in integer minor units.
class MinorAmountPadController extends DecimalAmountPadController {
  MinorAmountPadController(
    this.amount,
    this.minorUnit, {
    required int maxDigits,
  }) : super(TextEditingController(), minorUnit, maxDigits: maxDigits) {
    amount.addListener(_syncFromAmount);
    _input.addListener(_syncFromInput);
    refresh();
  }

  final ValueNotifier<int> amount;
  final int Function() minorUnit;

  int get _parsed {
    final text = _input.text;
    final value = text.endsWith(',')
        ? text.substring(0, text.length - 1)
        : text;
    return parseMinorAmount(value, minorUnit()) ?? 0;
  }

  void _syncFromInput() => amount.value = _parsed;

  void _syncFromAmount() {
    if (_parsed != amount.value) refresh();
  }

  void refresh() {
    _input.text = amount.value == 0
        ? ''
        : formatMinorAmount(amount.value, minorUnit(), grouping: false);
  }

  @override
  void dispose() {
    amount.removeListener(_syncFromAmount);
    super.dispose();
    _input.dispose();
  }
}

class AmountPadController extends AmountEntryController {
  AmountPadController({
    ValueNotifier<int>? amount,
    this.minValue,
    this.maxValue,
    int initialValue = 0,
    NumberFormat? formatter,
  }) : _amount = amount,
       formatter = formatter ?? NumberFormat.decimalPattern('id_ID') {
    _value = amount?.value ?? initialValue;
    _rawExpr = _value.toString();
    _amount?.addListener(_onExternalChange);
  }

  @override
  void open({GlobalKey? field}) {
    if (isOpen) return;
    _lastExpressionPretty = '';
    super.open(field: field);
  }

  final ValueNotifier<int>? _amount;
  final int? minValue;
  final int? maxValue;
  final NumberFormat formatter;

  late int _value;
  late String _rawExpr;
  String _lastExpressionPretty = '';
  String? _limitMessage;
  Timer? _limitTimer;

  /// Token index -> "10%" style display override (see _PercentMark).
  final Map<int, _PercentMark> _percentMarks = {};

  int get value => _value;
  @override
  String get displayText => formatter.format(_value);
  String get rawExpr => _rawExpr;
  String? get limitMessage => _limitMessage;
  bool get hasOperator => ExpressionMath.hasOperator(_rawExpr);
  bool get canReset => _value != 0 || hasOperator;

  String get _currentPretty => ExpressionMath._prettyExpressionWithPercentMarks(
    _rawExpr,
    formatter,
    _percentMarks,
  );

  /// The tape text: the live expression, or the last finished one.
  String get historyText =>
      hasOperator ? _currentPretty : _lastExpressionPretty;

  // ---- external sync -------------------------------------------------

  void _onExternalChange() {
    final v = _amount!.value;
    if (v == _value) return;
    setValue(v, pushToNotifier: false);
  }

  void _push() {
    if (_amount != null && _amount.value != _value) _amount.value = _value;
  }

  /// Replace everything with a plain value and clear history.
  void setValue(int v, {bool pushToNotifier = true}) {
    v = ExpressionMath.clamp(v, min: minValue, max: maxValue);
    _rawExpr = v.toString();
    _value = v;
    _lastExpressionPretty = '';
    _percentMarks.clear();
    if (pushToNotifier) _push();
    notifyListeners();
  }

  // ---- key handlers --------------------------------------------------

  void _applyRaw(String raw) {
    if (!ExpressionMath.hasOperator(_rawExpr)) {
      _lastExpressionPretty = '';
    }

    final sanitized = ExpressionMath.sanitize(raw);
    final rawTotal = ExpressionMath.total(sanitized);
    final clamped = ExpressionMath.clamp(
      rawTotal,
      min: minValue,
      max: maxValue,
    );
    final hitLimit = rawTotal != clamped;

    if (hitLimit) {
      HapticFeedback.heavyImpact();
      _rawExpr = clamped.toString();
      _value = clamped;
      _percentMarks.clear();
      _flagLimit(
        rawTotal > clamped ? tr('Reached maximum') : tr('Reached minimum'),
      );
    } else {
      _rawExpr = sanitized;
      _value = clamped;
    }
    _push();
    notifyListeners();
  }

  void _flagLimit(String message) {
    _limitTimer?.cancel();
    _limitMessage = message;
    _limitTimer = Timer(const Duration(milliseconds: 1400), () {
      _limitMessage = null;
      notifyListeners();
    });
  }

  @override
  void tapDigit(String d) => _applyRaw(_rawExpr + d);
  void tapOperator(String op) {
    if (_rawExpr == '0') return;
    _applyRaw(ExpressionMath.withOperator(_rawExpr, op));
  }

  void add(int amount) =>
      _applyRaw(ExpressionMath.appendTerm(_rawExpr, '+', amount));
  void subtract(int amount) =>
      _applyRaw(ExpressionMath.appendTerm(_rawExpr, '-', amount));

  @override
  void tapBackspace() {
    _applyRaw(ExpressionMath.backspace(_rawExpr));
    if (_percentMarks.isEmpty) return;
    final digits = ExpressionMath.tokenDigits(_rawExpr);
    _percentMarks.removeWhere((index, mark) {
      if (index >= digits.length) return true;
      return digits[index] != mark.expectedDigits;
    });
    notifyListeners();
  }

  void tapPercent() {
    final result = ExpressionMath.computePercent(_rawExpr);
    if (result == null) return;

    final trackable = result.op == '+' || result.op == '-' || result.op.isEmpty;
    if (!trackable) {
      _applyRaw(result.resolvedRawExpr);
      _percentMarks.clear();
      notifyListeners();
      return;
    }

    final index = result.rawExprBeforeTerm.isEmpty
        ? 0
        : ExpressionMath.tokenDigits(result.rawExprBeforeTerm).length;
    final expectedDigits =
        ExpressionMath.lastTokenDigits(result.resolvedRawExpr) ?? '';

    _applyRaw(result.resolvedRawExpr);
    _percentMarks[index] = _PercentMark(
      '${result.percentDigits}%',
      expectedDigits,
    );
    notifyListeners();
  }

  @override
  void clear() {
    _limitTimer?.cancel();
    _limitMessage = null;
    setValue(minValue ?? 0);
  }

  /// "=": collapse the expression into its result, keeping it on the tape.
  @override
  void commit() {
    if (hasOperator) _lastExpressionPretty = _currentPretty;
    _rawExpr = _value.toString();
    _percentMarks.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _limitTimer?.cancel();
    _amount?.removeListener(_onExternalChange);
    super.dispose();
  }
}

/// Slides the whole panel, including its bottom inset, from the bottom edge.
/// Keep the outgoing keys mounted until the reverse animation finishes.
class NumberPadDock extends StatefulWidget {
  const NumberPadDock({super.key, required this.child, this.keyboardInset = 0});

  final Widget? child;
  final double keyboardInset;

  // The host already reserves the bottom safe area.
  static double keyboardInsetOf(BuildContext context) => math.max(
    0.0,
    MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.viewPaddingOf(context).bottom,
  );

  @override
  State<NumberPadDock> createState() => _NumberPadDockState();
}

class _NumberPadDockState extends State<NumberPadDock>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: AppMotion.emphasized,
    reverseDuration: AppMotion.transition,
  );
  late final _progress = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInOutCubic,
  );
  Widget? _panel;
  Size? _screenSize;
  double? _keyboardHeight;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (_screenSize != size) {
      _screenSize = size;
      _keyboardHeight = widget.keyboardInset > 0 ? widget.keyboardInset : null;
    }
    _updateMotion();
  }

  @override
  void didUpdateWidget(NumberPadDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the peak for this opening, ignoring shrinking dismissal frames.
    if (widget.keyboardInset > 0) {
      _keyboardHeight = oldWidget.keyboardInset == 0
          ? widget.keyboardInset
          : math.max(_keyboardHeight ?? 0.0, widget.keyboardInset);
    }
    if ((oldWidget.child == null) != (widget.child == null)) _updateMotion();
  }

  void _updateMotion() {
    final open = widget.child != null;
    // The native keyboard already animates the handoff over the dock.
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        (open && MediaQuery.viewInsetsOf(context).bottom > 0)) {
      _motion.value = open ? 1 : 0;
    } else if (open && !_motion.isForwardOrCompleted) {
      _motion.forward();
    } else if (!open && _motion.isForwardOrCompleted) {
      _motion.reverse();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Freeze the outgoing rows while the native keyboard starts to rise.
    if (widget.child case final child?) {
      _panel = _PadSizing(keyboardHeight: _keyboardHeight, child: child);
    }
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        if (_motion.isDismissed && widget.child == null) {
          _panel = null;
          return const SizedBox.shrink();
        }
        return ClipRect(
          clipBehavior: _motion.isCompleted ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topCenter,
            widthFactor: 1,
            heightFactor: _progress.value,
            child: IgnorePointer(ignoring: widget.child == null, child: _panel),
          ),
        );
      },
    );
  }
}

class _PadSizing extends InheritedWidget {
  const _PadSizing({required this.keyboardHeight, required super.child});

  final double? keyboardHeight;

  @override
  bool updateShouldNotify(_PadSizing oldWidget) =>
      keyboardHeight != oldWidget.keyboardHeight;
}

/// The docked amount keypad with optional arithmetic for whole-amount entry.
class NumberPad extends StatefulWidget {
  final AmountEntryController controller;
  final bool enableCalculator;
  final String? zeroShortcut;

  const NumberPad({
    super.key,
    required this.controller,
    this.enableCalculator = true,
    this.zeroShortcut,
  }) : assert(
         zeroShortcut == null ||
             zeroShortcut == '0' ||
             zeroShortcut == '00' ||
             zeroShortcut == '000',
       );

  static NumberPad? docked(
    BuildContext context,
    AmountEntryController controller, {
    bool enableCalculator = true,
    String? zeroShortcut,
  }) {
    if (!controller.isOpen) return null;
    return NumberPad(
      key: ObjectKey(controller),
      controller: controller,
      enableCalculator: enableCalculator,
      zeroShortcut: zeroShortcut,
    );
  }

  @override
  State<NumberPad> createState() => _NumberPadState();
}

class _NumberPadState extends State<NumberPad> {
  bool _showOperations = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildPanel);

  Widget _buildPanel(BuildContext context, BoxConstraints constraints) {
    final controller = widget.controller;
    final amount = controller is AmountPadController ? controller : null;
    final calculator = widget.enableCalculator ? amount : null;
    final showOperations = calculator != null && _showOperations;
    final sizing = context.dependOnInheritedWidgetOfExactType<_PadSizing>();
    final screenHeight = MediaQuery.sizeOf(context).height;
    final panelLimit = math.min(constraints.maxHeight, screenHeight * .5);
    // Four rows share the keyboard height after the bottom margin, two
    // panel insets and three gaps. Calculator controls grow above the rows.
    const gap = AppDimensions.space8;
    const minimumPanel = 4 * AppDimensions.touchTarget + 5 * gap;
    final verticalPadding = panelLimit < minimumPanel
        ? AppDimensions.space4
        : gap;
    final keyboardHeight = sizing?.keyboardHeight;
    final target = keyboardHeight == null
        ? 4 * AppDimensions.controlHeight + 5 * gap
        : keyboardHeight - gap;
    final keyHeight = sizing == null
        ? AppDimensions.touchTarget
        : ((math.min(target, panelLimit) - 3 * gap - 2 * verticalPadding) / 4)
              .clamp(
                AppDimensions.touchTarget,
                AppDimensions.controlHeight + AppDimensions.space16,
              );
    return TapRegion(
      groupId: controller,
      child: FormFieldSurface(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: showOperations ? screenHeight * .55 : panelLimit,
          ),
          child: SingleChildScrollView(
            reverse: true,
            padding: EdgeInsets.symmetric(
              horizontal: gap,
              vertical: verticalPadding,
            ),
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final limit = amount?.limitMessage;
                final history = calculator?.historyText ?? '';
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (limit != null || history.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.space16,
                          vertical: AppDimensions.space8,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: limit != null
                              ? Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    limit,
                                    style: context.text.labelMedium?.copyWith(
                                      color: context.extra.error.onContainer,
                                    ),
                                  ),
                                )
                              : _ExpressionTape(
                                  text: history,
                                  color: context.colors.onSurface,
                                ),
                        ),
                      ),

                    _CalcKeypad(
                      keyHeight: keyHeight,
                      controller: controller,
                      zeroShortcut:
                          widget.zeroShortcut ??
                          (controller.decimalSeparator == null ? '000' : '00'),
                      calculator: calculator,
                      showOperations: showOperations,
                      onToggleOperations: () => setState(() {
                        _showOperations = !_showOperations;
                      }),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The small expression "tape". If it fits, it's right-aligned like a
/// calculator display. If it's too long, it becomes horizontally scrollable
/// and jumps to the end whenever it changes, so the term you just added
/// stays visible instead of being pushed off past an ellipsis.
class _ExpressionTape extends StatefulWidget {
  final String text;
  final Color color;

  const _ExpressionTape({required this.text, required this.color});

  @override
  State<_ExpressionTape> createState() => _ExpressionTapeState();
}

class _ExpressionTapeState extends State<_ExpressionTape> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
  }

  @override
  void didUpdateWidget(covariant _ExpressionTape oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
    }
  }

  void _jumpToEnd() {
    if (!_controller.hasClients) return;
    _controller.jumpTo(_controller.position.maxScrollExtent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.text.labelMedium?.copyWith(
      color: widget.color,
      fontFeatures: AppTypography.tabularFigures,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 1,
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();

        final overflows = painter.width > constraints.maxWidth;
        painter.dispose();

        if (!overflows) {
          return Align(
            alignment: Alignment.centerRight,
            child: Text(widget.text, style: style),
          );
        }

        return SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Text(widget.text, maxLines: 1, softWrap: false, style: style),
        );
      },
    );
  }
}

/// Digits, editing controls, and the optional calculator operation rows.
class _CalcKeypad extends StatelessWidget {
  const _CalcKeypad({
    required this.keyHeight,
    required this.controller,
    required this.zeroShortcut,
    required this.calculator,
    required this.showOperations,
    required this.onToggleOperations,
  });

  final double keyHeight;
  final AmountEntryController controller;
  final String zeroShortcut;
  final AmountPadController? calculator;
  final bool showOperations;
  final VoidCallback onToggleOperations;

  @override
  Widget build(BuildContext context) {
    final entry = controller;
    final calculator = this.calculator;
    final signed = entry is DecimalAmountPadController && entry.allowNegative
        ? entry
        : null;
    final colors = context.colors;
    final keyStyle = TextButton.styleFrom(
      backgroundColor: colors.surfaceContainerLow,
      foregroundColor: colors.onSurface,
      minimumSize: Size(0, keyHeight),
      padding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: AppDimensions.controlRadius,
      ),
    );
    const gap = AppDimensions.space8;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keyWidth = (constraints.maxWidth - 3 * gap) / 4;

        Widget textKey(
          String label,
          VoidCallback? onPressed, {
          int columns = 1,
        }) {
          return SizedBox(
            width: keyWidth * columns + gap * (columns - 1),
            child: TextButton(
              style: keyStyle,
              onPressed: onPressed,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          );
        }

        Row digitRow(List<String> digits, {Widget? control}) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              for (final digit in digits)
                textKey(
                  digit,
                  digit == ',' && entry.decimalSeparator == null
                      ? null
                      : () => controller.tapDigit(digit),
                ),
              if (control != null) SizedBox(width: keyWidth, child: control),
            ],
          );
        }

        return Column(
          spacing: gap,
          children: [
            // Keep the operation rows grouped so the buttons below retain
            // their pressed and focus states when the group is toggled.
            if (showOperations && calculator != null)
              Column(
                spacing: gap,
                children: [
                  // Row(
                  //   spacing: gap,
                  //   children: [
                  //     textKey('Clear', controller.clear, columns: 2),
                  //     textKey('%', controller.tapPercent),
                  //     textKey('=', controller.commit),
                  //   ],
                  // ),
                  Row(
                    spacing: gap,
                    children: [
                      for (final op in const ['+', '-', '*', '/'])
                        textKey(
                          ExpressionMath._displaySymbol(op),
                          () => calculator.tapOperator(op),
                        ),
                    ],
                  ),
                ],
              ),
            digitRow(
              const ['1', '2', '3'],
              control: IconButton(
                tooltip: context.tr('Backspace'),
                style: keyStyle,
                onPressed: controller.tapBackspace,
                icon: const Icon(
                  PhosphorIconsBold.backspace,
                  size: AppDimensions.iconSize,
                ),
              ),
            ),
            digitRow(
              const ['4', '5', '6'],
              control: calculator == null
                  ? IconButton(
                      tooltip: context.tr('Clear amount'),
                      style: keyStyle,
                      onPressed: controller.clear,
                      icon: const Icon(PhosphorIconsBold.eraser),
                    )
                  : IconButton(
                      tooltip: showOperations
                          ? context.tr('Hide calculator operations')
                          : context.tr('Show calculator operations'),
                      style: showOperations
                          ? keyStyle.copyWith(
                              backgroundColor: WidgetStatePropertyAll(
                                colors.secondaryContainer,
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                colors.onSecondaryContainer,
                              ),
                            )
                          : keyStyle,
                      isSelected: showOperations,
                      onPressed: onToggleOperations,
                      icon: const Icon(PhosphorIconsBold.calculator),
                      selectedIcon: const Icon(PhosphorIconsFill.calculator),
                    ),
            ),
            Row(
              spacing: gap,
              children: [
                Column(
                  spacing: gap,
                  children: [
                    digitRow(const ['7', '8', '9']),
                    digitRow([
                      zeroShortcut,
                      '0',
                      entry.decimalSeparator ?? ',',
                    ]),
                  ],
                ),
                Column(
                  spacing: gap,
                  children: [
                    if (signed != null)
                      Tooltip(
                        message: context.tr('Change sign'),
                        child: textKey('±', signed.toggleSign),
                      ),
                    SizedBox(
                      width: keyWidth,
                      height: signed == null ? keyHeight * 2 + gap : keyHeight,
                      child: IconButton(
                        tooltip: context.tr('Hide keypad'),
                        style: keyStyle,
                        onPressed: controller.done,
                        icon: const Icon(PhosphorIconsBold.keyboard),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
