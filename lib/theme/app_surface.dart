import 'package:flutter/material.dart';

import 'app_dimensions.dart';
import 'glass.dart';
import 'navigation_glass.dart';

abstract final class AppSurface {
  static Color overlay(ColorScheme colors) =>
      colors.brightness == Brightness.dark
      ? colors.surfaceContainer
      : colors.surface;

  static List<BoxShadow> shadows(ColorScheme colors) => [
    if (colors.brightness == Brightness.light) ...[
      BoxShadow(
        color: colors.shadow.withValues(alpha: 0.14),
        blurRadius: 12,
        offset: const Offset(0, 5),
      ),
      BoxShadow(
        color: colors.shadow.withValues(alpha: 0.06),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
    ],
  ];

  static BorderSide edge(ColorScheme colors) =>
      colors.brightness == Brightness.dark
      ? BorderSide(color: colors.outlineVariant)
      : BorderSide.none;

  static double elevation(ColorScheme colors) =>
      colors.brightness == Brightness.light ? 3 : 0;

  static Color shadowColor(ColorScheme colors) =>
      colors.brightness == Brightness.light
      ? colors.shadow.withValues(alpha: 0.38)
      : Colors.transparent;
}

class RaisedSurface extends StatelessWidget {
  const RaisedSurface({
    super.key,
    this.color,
    this.shape,
    this.floating = false,
    required this.child,
  });

  final Color? color;
  final ShapeBorder? shape;
  final bool floating;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final glass = theme.extension<GlassStyle>();
    final surfaceShape =
        shape ??
        RoundedRectangleBorder(
          borderRadius: AppDimensions.controlRadius,
          side: AppSurface.edge(colors),
        );
    if (glass != null && surfaceShape is OutlinedBorder) {
      if (floating) {
        return NavigationGlass(style: glass, shape: surfaceShape, child: child);
      }
      final tint = color;
      return GlassPanel(
        style: glass,
        shape: surfaceShape,
        gradient: tint == null || tint == colors.surface
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(tint, Colors.white, .12)!.withAlpha(224),
                  tint.withAlpha(202),
                  tint.withAlpha(234),
                ],
              ),
        child: child,
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: surfaceShape,
        shadows: AppSurface.shadows(colors),
      ),
      child: Material(
        color: color ?? colors.surface,
        shape: surfaceShape,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
