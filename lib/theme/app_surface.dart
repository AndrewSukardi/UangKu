import 'package:flutter/material.dart';

import 'app_dimensions.dart';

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
  const RaisedSurface({super.key, this.color, this.shape, required this.child});

  final Color? color;
  final ShapeBorder? shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final surfaceShape =
        shape ??
        RoundedRectangleBorder(
          borderRadius: AppDimensions.controlRadius,
          side: AppSurface.edge(colors),
        );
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
