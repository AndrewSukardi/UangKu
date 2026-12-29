import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:UangKu/widgets/pressable.dart';

/// Shared optical properties for Glass Dark. Repeated rows use a tint and
/// reflection, reserving backdrop sampling for controls over moving content.
class GlassStyle extends ThemeExtension<GlassStyle> {
  const GlassStyle({
    required this.backdrop,
    required this.glow,
    required this.panel,
    required this.rim,
    required this.shadow,
  });

  final LinearGradient backdrop;
  final Color glow;
  final LinearGradient panel;
  final Color rim;
  final Color shadow;

  // Neutral controls let the local background supply their hue. The denser
  // overlay keeps text readable above photos or a second layer of text.
  BorderSide get edge => BorderSide(color: rim);
  Color get control => const Color(0x64192E49);
  Color get overlay => const Color(0xEC14243B);
  Color get inset => const Color(0x5210243C);

  static const sheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0, 0.32, 0.72, 1],
    colors: [
      Color(0x29E1F7FF),
      Color(0x0DCCE7FF),
      Color(0x04B9DEFF),
      Color(0x1BBDD5FF),
    ],
  );

  // Keep the visible disc inside the original 48 dp toolbar tap target.
  Widget toolbarIcon(Widget icon) => DecoratedBox(
    decoration: BoxDecoration(shape: BoxShape.circle, color: control),
    child: GlassFinish(
      shape: const CircleBorder(),
      rim: rim,
      child: SizedBox.square(dimension: 34, child: Center(child: icon)),
    ),
  );

  ButtonLayerBuilder buttonLayer({
    OutlinedBorder shape = const StadiumBorder(),
    bool lens = false,
  }) => (context, states, child) {
    final enabled = !states.contains(WidgetState.disabled);
    final content = Pressable.feedback(
      enabled: enabled,
      child: child ?? const SizedBox.shrink(),
    );
    if (!enabled) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape.copyWith(side: BorderSide(color: rim.withAlpha(48))),
        ),
        child: content,
      );
    }
    final finish = GlassFinish(
      shape: shape,
      rim: states.contains(WidgetState.pressed) ? Colors.white60 : rim,
      child: content,
    );
    // Some Material buttons explicitly use Clip.none. A BackdropFilter
    // otherwise samples and repaints the whole enclosing scroll viewport.
    return lens
        ? ClipPath.shape(
            shape: shape,
            child: GlassLens(child: finish),
          )
        : finish;
  };

  static const dark = GlassStyle(
    backdrop: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF075266), Color(0xFF081329), Color(0xFF423680)],
    ),
    glow: Color(0xFF00545B),
    panel: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0x8042627D), Color(0x50192E47), Color(0x70404670)],
    ),
    rim: Color(0x58D4F7FF),
    shadow: Color(0x34020B1B),
  );

  List<BoxShadow> get shadows => [
    BoxShadow(color: shadow, blurRadius: 14, offset: const Offset(0, 5)),
  ];

  @override
  GlassStyle copyWith({
    LinearGradient? backdrop,
    Color? glow,
    LinearGradient? panel,
    Color? rim,
    Color? shadow,
  }) => GlassStyle(
    backdrop: backdrop ?? this.backdrop,
    glow: glow ?? this.glow,
    panel: panel ?? this.panel,
    rim: rim ?? this.rim,
    shadow: shadow ?? this.shadow,
  );

  @override
  GlassStyle lerp(GlassStyle? other, double t) => other == null
      ? this
      : GlassStyle(
          backdrop: LinearGradient.lerp(backdrop, other.backdrop, t)!,
          glow: Color.lerp(glow, other.glow, t)!,
          panel: LinearGradient.lerp(panel, other.panel, t)!,
          rim: Color.lerp(rim, other.rim, t)!,
          shadow: Color.lerp(shadow, other.shadow, t)!,
        );
}

/// Give each page its own opaque backing during route transitions. Keep
/// the child at the same depth when switching appearance mid-form.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = theme.extension<GlassStyle>();
    return DecoratedBox(
      decoration: BoxDecoration(gradient: glass?.backdrop),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: glass == null
              ? null
              : RadialGradient(
                  center: const Alignment(-1.4, 0.85),
                  radius: 1.65,
                  stops: const [0, 0.45, 0.68, 0.76, 0.82, 1],
                  colors: [
                    glass.glow,
                    glass.glow.withAlpha(40),
                    glass.glow.withAlpha(150),
                    glass.glow.withAlpha(220),
                    glass.glow.withAlpha(30),
                    glass.glow.withAlpha(0),
                  ],
                ),
        ),
        child: child,
      ),
    );
  }
}

/// A shared reflection for surfaces already clipped by Material. It paints
/// the edge over the content and the translucent fill behind it.
class GlassFinish extends StatelessWidget {
  const GlassFinish({
    super.key,
    required this.shape,
    required this.rim,
    required this.child,
    this.gradient = GlassStyle.sheen,
  });

  final OutlinedBorder shape;
  final Color rim;
  final Gradient gradient;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _GlassRim(shape, rim),
    child: DecoratedBox(
      decoration: ShapeDecoration(shape: shape, gradient: gradient),
      child: child,
    ),
  );
}

/// Only the backdrop is filtered. Each live lens owns its shader instance
/// because the engine sets the input size and texture on every draw.
class GlassLens extends StatefulWidget {
  const GlassLens({super.key, required this.child});

  final Widget child;

  @override
  State<GlassLens> createState() => _GlassLensState();
}

class _GlassLensState extends State<GlassLens> {
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/navigation_glass.frag',
  );
  static final _blur = ui.ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5);
  ui.FragmentShader? _shader;
  ui.ImageFilter _filter = _blur;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _loadLens();
  }

  Future<void> _loadLens() async {
    try {
      final program = await _program;
      if (!mounted) return;
      final shader = _shader = program.fragmentShader();
      final filter = ui.ImageFilter.compose(
        inner: _blur,
        outer: ui.ImageFilter.shader(shader),
      );
      setState(() => _filter = filter);
    } catch (error) {
      debugPrint('Using glass blur without refraction: $error');
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BackdropFilter(filter: _filter, child: widget.child);
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.style,
    required this.shape,
    required this.child,
    this.floating = false,
    this.gradient,
    this.lens = false,
  });

  final GlassStyle style;
  final OutlinedBorder shape;
  final Widget child;
  final bool floating;
  final Gradient? gradient;
  final bool lens;
  static final _sheetBlur = ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7);

  @override
  Widget build(BuildContext context) {
    final outline = shape.copyWith(side: BorderSide.none);
    final panel = GlassFinish(
      shape: outline,
      rim: style.rim,
      gradient: gradient ?? style.panel,
      child: child,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(shape: outline, shadows: style.shadows),
      child: Material(
        type: MaterialType.transparency,
        shape: outline,
        clipBehavior: Clip.antiAlias,
        child: lens
            ? GlassLens(child: panel)
            : floating
            ? BackdropFilter(
                filter: _sheetBlur,
                child: ColoredBox(
                  color: style.overlay.withAlpha(156),
                  child: panel,
                ),
              )
            : panel,
      ),
    );
  }
}

/// Two opposing highlights give the clipped edge a rounded reflection.
class _GlassRim extends CustomPainter {
  const _GlassRim(this.shape, this.color);
  final OutlinedBorder shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide <= 1) return;
    final rect = Offset.zero & size;
    final dim = color.withValues(alpha: color.a * 0.28);
    final reflection = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, 0.27, 0.55, 0.84, 1],
      colors: [
        Color.lerp(color, Colors.white, 0.52)!,
        color,
        dim,
        color,
        Color.lerp(color, Colors.white, 0.26)!,
      ],
    );
    // A soft inner reflection gives the lip depth without another filter pass.
    if (size.shortestSide > 6) {
      final lip = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, .2, .76, 1],
        colors: [
          color.withAlpha(27),
          color.withAlpha(0),
          color.withAlpha(0),
          color.withAlpha(14),
        ],
      );
      canvas.drawPath(
        shape.getOuterPath(rect.deflate(1.8)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..shader = lip.createShader(rect),
      );
    }
    canvas.drawPath(
      shape.getOuterPath(rect.deflate(0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = reflection.createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRim oldDelegate) =>
      color != oldDelegate.color || shape != oldDelegate.shape;
}
