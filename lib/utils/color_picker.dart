import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

// ════════════════════════════════════════════════════════════════════════
// Public API
// ════════════════════════════════════════════════════════════════════════

/// Result of the picker. [hex] is '#RRGGBB', or null if the user went back to
/// the default colour. The sheet returns null (not a ColorChoice) when it is
/// dismissed without pressing Apply.
class ColorChoice {
  final String? hex;
  const ColorChoice(this.hex);
}

/// '#RRGGBB' → Color, or null if it isn't a valid 6-digit hex.
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  final h = hex.replaceFirst('#', '');
  if (h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// Color → '#RRGGBB' (upper-case, no alpha).
String colorToHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Opens the colour picker bottom sheet.
///  - [defaultHex]  the colour shown when nothing custom is chosen.
///  - [selectedHex] the current custom colour, or null if on default.
///
/// Resolves to a [ColorChoice] on Apply, or null if dismissed.
Future<ColorChoice?> showColorPickerSheet(
  BuildContext context, {
  required String defaultHex,
  String? selectedHex,
  String title = 'Pick a color',
}) {
  return showPickerSheet<ColorChoice>(
    context: context,
    compactMaxFraction: .9,
    builder: (_) => _ColorPickerSheet(
      title: title,
      defaultHex: defaultHex,
      selectedHex: selectedHex,
    ),
  );
}

// ════════════════════════════════════════════════════════════════════════
// Sheet
// ════════════════════════════════════════════════════════════════════════

enum _PickerTab { wheel, rgb, hsb }

String _tabLabel(_PickerTab t) => switch (t) {
  _PickerTab.wheel => tr('Color wheel'),
  _PickerTab.rgb => 'RGB',
  _PickerTab.hsb => 'HSB',
};

class _ColorPickerSheet extends StatefulWidget {
  final String title;
  final String defaultHex;
  final String? selectedHex; // null = default

  const _ColorPickerSheet({
    required this.title,
    required this.defaultHex,
    required this.selectedHex,
  });

  @override
  State<_ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<_ColorPickerSheet> {
  _PickerTab _tab = _PickerTab.wheel;
  bool _copied = false;
  late bool _isDefault = widget.selectedHex == null;

  /// Exact hex while untouched or typed (avoids HSV rounding drift).
  late String? _exactHex = widget.selectedHex ?? widget.defaultHex;
  late HSVColor _hsv = HSVColor.fromColor(parseHexColor(_exactHex)!);

  Color get _color => _hsv.toColor();
  String get _hex => _exactHex ?? colorToHex(_color);

  void _setHsv(HSVColor v) => setState(() {
    _hsv = v;
    _exactHex = null;
    _isDefault = false;
  });

  void _setHex(String hex) => setState(() {
    _isDefault = false;
    _exactHex = hex;
    _hsv = HSVColor.fromColor(parseHexColor(hex)!);
  });

  void _setColor(Color c) => _setHex(colorToHex(c));

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _hex));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) setState(() => _copied = false);
  }

  Widget _controls() {
    switch (_tab) {
      case _PickerTab.wheel:
        return Column(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: _ColorWheel(
                  hue: _hsv.hue,
                  saturation: _hsv.saturation,
                  value: _hsv.value,
                  onChanged: (h, s) =>
                      _setHsv(_hsv.withHue(h).withSaturation(s)),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            _GradientSlider(
              label: tr('BRIGHTNESS'),
              value: _hsv.value,
              max: 100,
              colors: [
                _hsv.withValue(0).toColor(),
                _hsv.withValue(1).toColor(),
              ],
              onChanged: (v) => _setHsv(_hsv.withValue(v)),
            ),
          ],
        );

      case _PickerTab.hsb:
        return Column(
          children: [
            _GradientSlider(
              label: tr('HUE'),
              value: _hsv.hue / 360,
              max: 360,
              colors: [
                for (var h = 0; h <= 360; h += 60)
                  HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
              ],
              onChanged: (v) => _setHsv(_hsv.withHue(v * 360)),
            ),
            const SizedBox(height: AppDimensions.space16),
            _GradientSlider(
              label: tr('SATURATION'),
              value: _hsv.saturation,
              max: 100,
              colors: [
                _hsv.withSaturation(0).toColor(),
                _hsv.withSaturation(1).toColor(),
              ],
              onChanged: (v) => _setHsv(_hsv.withSaturation(v)),
            ),
            const SizedBox(height: AppDimensions.space16),
            _GradientSlider(
              label: tr('BRIGHTNESS'),
              value: _hsv.value,
              max: 100,
              colors: [
                _hsv.withValue(0).toColor(),
                _hsv.withValue(1).toColor(),
              ],
              onChanged: (v) => _setHsv(_hsv.withValue(v)),
            ),
          ],
        );

      case _PickerTab.rgb:
        final c = _color;
        final r = (c.r * 255).round();
        final g = (c.g * 255).round();
        final b = (c.b * 255).round();
        Color rgb(int r, int g, int b) => Color.fromARGB(255, r, g, b);
        return Column(
          children: [
            _GradientSlider(
              label: tr('RED'),
              value: r / 255,
              max: 255,
              colors: [rgb(0, g, b), rgb(255, g, b)],
              onChanged: (v) => _setColor(rgb((v * 255).round(), g, b)),
            ),
            const SizedBox(height: AppDimensions.space16),
            _GradientSlider(
              label: tr('GREEN'),
              value: g / 255,
              max: 255,
              colors: [rgb(r, 0, b), rgb(r, 255, b)],
              onChanged: (v) => _setColor(rgb(r, (v * 255).round(), b)),
            ),
            const SizedBox(height: AppDimensions.space16),
            _GradientSlider(
              label: tr('BLUE'),
              value: b / 255,
              max: 255,
              colors: [rgb(r, g, 0), rgb(r, g, 255)],
              onChanged: (v) => _setColor(rgb(r, g, (v * 255).round())),
            ),
          ],
        );
    }
  }

  Widget _hexHeader(BuildContext context, Color onColor) {
    final hexStyle = context.text.headlineSmall?.copyWith(
      fontWeight: FontWeight.bold,
      color: onColor,
    );

    return SizedBox(
      height: 90,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppDimensions.space24,
          end: AppDimensions.space8,
        ),
        child: Row(
          children: [
            Expanded(
              child: _SyncedField(
                text: _hex.substring(1),
                style: hexStyle,
                maxLength: 6,
                textCapitalization: TextCapitalization.characters,
                formatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                  TextInputFormatter.withFunction(
                    (oldValue, newValue) =>
                        newValue.copyWith(text: newValue.text.toUpperCase()),
                  ),
                ],
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  prefixText: '#',
                  hintText: '34A867',
                  prefixStyle: hexStyle,
                  constraints: const BoxConstraints(),
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (value) {
                  if (value.length == 6) _setHex('#$value');
                },
              ),
            ),
            IconButton(
              tooltip: _copied
                  ? context.tr('Hex color copied')
                  : context.tr('Copy hex color'),
              onPressed: _copy,
              icon: Icon(
                _copied
                    ? PhosphorIconsRegular.check
                    : PhosphorIconsRegular.copy,
                size: AppDimensions.iconSize,
                color: onColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;

    return PickerSheetBody(
      title: context.tr(widget.title),
      footer: Padding(
        padding: AppDimensions.formHorizontalPadding.copyWith(
          bottom: AppDimensions.space16,
        ),
        child: FilledButton(
          onPressed: () =>
              Navigator.pop(context, ColorChoice(_isDefault ? null : _hex)),
          child: Text(context.tr('Apply')),
        ),
      ),
      child: SingleChildScrollView(
        padding: AppDimensions.formHorizontalPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── coloured header + white panel that overlaps it ──
            Stack(
              children: [
                // coloured background only
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 150,
                  child: AnimatedContainer(
                    duration: AppMotion.fastFor(context),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: AppDimensions.cardRadius,
                    ),
                  ),
                ),

                // foreground: hex row above the box, then the white panel
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _hexHeader(context, onColor),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.space8,
                        0,
                        AppDimensions.space8,
                        AppDimensions.space8,
                      ),
                      child: FormFieldSurface(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppDimensions.space16,
                            AppDimensions.space16,
                            AppDimensions.space16,
                            AppDimensions.space8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FormTypeTabs(
                                labels: {
                                  for (final tab in _PickerTab.values)
                                    tab: _tabLabel(tab),
                                },
                                selected: _tab,
                                onSelected: (tab) {
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  setState(() => _tab = tab);
                                },
                              ),
                              const SizedBox(height: AppDimensions.space16),
                              KeyedSubtree(
                                key: ValueKey(_tab),
                                child: _controls(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// Building blocks
// ════════════════════════════════════════════════════════════════════════

/// Slider with a gradient track, a round thumb and a TYPEABLE value box.
/// [value] is 0..1; the box shows value * [max] and accepts 0..[max].
class _GradientSlider extends StatelessWidget {
  final String label;
  final double value;
  final int max;
  final List<Color> colors;
  final ValueChanged<double> onChanged; // 0..1

  const _GradientSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.colors,
    required this.onChanged,
  });

  static const double _thumb = 28;

  @override
  Widget build(BuildContext context) {
    final shown = (value.clamp(0.0, 1.0) * max).round();
    final valueWidth = math.max(
      AppDimensions.touchTarget,
      MediaQuery.textScalerOf(context).scale(AppDimensions.space24) +
          AppDimensions.space8,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: AppDimensions.space8,
          children: [
            Expanded(
              child: Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            SizedBox(
              width: valueWidth,
              child: _SyncedField(
                text: '$shown',
                maxLength: 3,
                showSurface: true,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                style: context.text.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                formatters: [_MaxIntFormatter(max)],
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '0',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterText: '',
                  constraints: BoxConstraints(),
                  contentPadding: EdgeInsetsDirectional.only(
                    // Balance EditableText's 2 dp caret and 1 dp gap.
                    start: AppDimensions.space8 / 2 + 3,
                    end: AppDimensions.space8 / 2,
                  ),
                ),
                onChanged: (s) {
                  final n = int.tryParse(s);
                  if (n != null) onChanged(n / max);
                },
              ),
            ),
          ],
        ),
        _buildTrack(),
      ],
    );
  }

  Widget _buildTrack() => LayoutBuilder(
    builder: (context, constraints) {
      const height = AppDimensions.touchTarget;
      const thumbInset = (height - _thumb) / 2;
      const trackInset = thumbInset + 6;
      final travel = constraints.maxWidth - _thumb;
      void update(Offset position) {
        if (travel > 0) {
          onChanged(((position.dx - _thumb / 2) / travel).clamp(0.0, 1.0));
        }
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => update(details.localPosition),
        onHorizontalDragStart: (details) => update(details.localPosition),
        onHorizontalDragUpdate: (details) => update(details.localPosition),
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                top: trackInset,
                bottom: trackInset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppDimensions.controlRadius,
                    gradient: LinearGradient(colors: colors),
                  ),
                ),
              ),
              Positioned(
                top: thumbInset,
                left: value.clamp(0.0, 1.0) * math.max(0, travel),
                child: Container(
                  width: _thumb,
                  height: _thumb,
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.colors.outline,
                      width: 1.5,
                    ),
                    boxShadow: AppSurface.shadows(context.colors),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A TextField that follows [text] from the outside, except while the user
/// is typing in it (so typing "7" isn't overwritten mid-edit).
class _SyncedField extends StatefulWidget {
  final String text;
  final ValueChanged<String> onChanged;
  final int maxLength;
  final List<TextInputFormatter> formatters;
  final TextStyle? style;
  final TextAlign textAlign;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final InputDecoration decoration;
  final bool showSurface;

  const _SyncedField({
    required this.text,
    required this.onChanged,
    required this.maxLength,
    required this.formatters,
    required this.decoration,
    this.style,
    this.textAlign = TextAlign.start,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.showSurface = false,
  });

  @override
  State<_SyncedField> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends State<_SyncedField> {
  late final _controller = TextEditingController(text: widget.text);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _sync(); // snap back to the real value on blur
    });
  }

  @override
  void didUpdateWidget(_SyncedField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_focus.hasFocus) _sync();
      });
    }
  }

  void _sync() {
    if (_controller.text != widget.text) _controller.text = widget.text;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      onChanged: widget.onChanged,
      maxLength: widget.maxLength,
      style: widget.style,
      textAlign: widget.textAlign,
      textAlignVertical: TextAlignVertical.center,
      keyboardType: widget.keyboardType,
      textCapitalization: widget.textCapitalization,
      inputFormatters: widget.formatters,
      decoration: widget.decoration,
    );
    final surface = widget.showSurface
        ? ListenableBuilder(
            listenable: _focus,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppDimensions.touchTarget - AppDimensions.space8,
              ),
              child: Center(heightFactor: 1, child: field),
            ),
            builder: (context, child) => FormFieldSurface(
              border: _focus.hasFocus
                  ? Border.all(color: context.extra.primaryAction, width: 2)
                  : null,
              child: child!,
            ),
          )
        : field;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _focus.requestFocus,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppDimensions.touchTarget),
        child: Center(heightFactor: 1, child: surface),
      ),
    );
  }
}

/// Digits only, clamped to [max] as the user types.
class _MaxIntFormatter extends TextInputFormatter {
  final int max;
  const _MaxIntFormatter(this.max);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final t = math.min(int.parse(digits), max).toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Round hue (angle) + saturation (radius) wheel.
class _ColorWheel extends StatelessWidget {
  final double hue; // 0..360
  final double saturation; // 0..1
  final double value; // 0..1 (only darkens the wheel)
  final void Function(double hue, double saturation) onChanged;

  const _ColorWheel({
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          final r = c.maxWidth / 2;

          void update(Offset p) {
            final dx = p.dx - r;
            final dy = p.dy - r;
            var h = math.atan2(dy, dx) * 180 / math.pi;
            if (h < 0) h += 360;
            onChanged(h, (math.sqrt(dx * dx + dy * dy) / r).clamp(0.0, 1.0));
          }

          return GestureDetector(
            onPanDown: (d) => update(d.localPosition),
            onPanUpdate: (d) => update(d.localPosition),
            child: CustomPaint(
              size: Size.square(c.maxWidth),
              painter: _WheelPainter(hue, saturation, value),
            ),
          );
        },
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  final double hue, saturation, value;
  const _WheelPainter(this.hue, this.saturation, this.value);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: r);

    // hue around the circle
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            for (var h = 0; h <= 360; h += 30)
              HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    // white in the middle = zero saturation
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white, Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
    // follow the brightness slider
    canvas.drawCircle(
      center,
      r,
      Paint()..color = Colors.black.withValues(alpha: 1 - value),
    );

    // marker
    final a = hue * math.pi / 180;
    final p = center + Offset(math.cos(a), math.sin(a)) * (saturation * r);
    canvas.drawCircle(
      p,
      11,
      Paint()..color = HSVColor.fromAHSV(1, hue, saturation, value).toColor(),
    );
    canvas.drawCircle(
      p,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter o) =>
      o.hue != hue || o.saturation != saturation || o.value != value;
}
