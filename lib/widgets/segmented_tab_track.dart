import 'package:flutter/material.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';

class SegmentedTabTrack extends StatelessWidget {
  const SegmentedTabTrack({
    super.key,
    required this.selectedIndex,
    required this.children,
    this.indicatorRadius = AppDimensions.controlRadius,
    this.indicatorShape,
    this.indicatorColor,
    this.verticalInset = AppDimensions.segmentedControlInset,
  });

  final int selectedIndex;
  final List<Widget> children;
  final BorderRadius indicatorRadius;
  final ShapeBorder? indicatorShape;
  final Color? indicatorColor;
  final double verticalInset;

  Decoration _indicator(BuildContext context) {
    final color = indicatorColor ?? context.colors.primaryContainer;
    final glass = context.theme.extension<GlassStyle>();
    if (glass != null && indicatorColor == null) {
      return ShapeDecoration(
        shape:
            indicatorShape ??
            RoundedRectangleBorder(borderRadius: indicatorRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, context.colors.primary, 0.27)!,
            color,
            Color.lerp(color, context.colors.primary, 0.12)!,
          ],
        ),
        shadows: glass.shadows,
      );
    }
    return switch (indicatorShape) {
      final shape? => ShapeDecoration(color: color, shape: shape),
      null => BoxDecoration(color: color, borderRadius: indicatorRadius),
    };
  }

  @override
  Widget build(BuildContext context) {
    const inset = AppDimensions.segmentedControlInset;
    // Each tab contributes half the gap to its neighbors and to the track edge.
    const halfGap = EdgeInsets.symmetric(horizontal: inset / 2);
    final count = children.length;
    return Padding(
      padding: halfGap,
      child: Stack(
        children: [
          if (selectedIndex >= 0)
            Positioned.fill(
              top: verticalInset,
              bottom: verticalInset,
              child: AnimatedAlign(
                alignment: AlignmentDirectional(
                  count == 1 ? 0 : 2 * selectedIndex / (count - 1) - 1,
                  0,
                ),
                curve: Curves.easeOutCubic,
                duration: AppMotion.transitionFor(context),
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: Padding(
                    padding: halfGap,
                    child: DecoratedBox(decoration: _indicator(context)),
                  ),
                ),
              ),
            ),
          Material(
            type: MaterialType.transparency,
            child: Row(
              children: [
                for (final child in children)
                  Expanded(
                    child: Padding(padding: halfGap, child: child),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
