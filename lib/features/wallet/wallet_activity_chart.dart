import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';

List<int> walletActivityBars(List<int> dailyValues) {
  const barCount = 5;
  final bars = List.filled(barCount, 0);
  final days = dailyValues.length;
  for (final (index, value) in dailyValues.indexed) {
    final bucket = days < barCount
        ? barCount - days + index
        : index * barCount ~/ days;
    bars[bucket] += value;
  }
  return bars;
}

class WalletActivityChart extends StatelessWidget {
  const WalletActivityChart({
    super.key,
    required this.values,
    required this.peak,
    required this.color,
    this.bars,
  });

  final List<int> values;
  final int peak;
  final Color color;
  final List<int>? bars;

  @override
  Widget build(BuildContext context) {
    if (bars case final values?) {
      return SizedBox(
        height: AppDimensions.space32,
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppDimensions.space4,
            children: [
              for (final value in values)
                Expanded(
                  child: AnimatedContainer(
                    duration: AppMotion.transitionFor(context),
                    curve: Curves.easeInOutCubic,
                    height:
                        AppDimensions.space4 +
                        (AppDimensions.space32 - AppDimensions.space4) *
                            (value / peak),
                    decoration: BoxDecoration(
                      color: value == 0 ? color.withValues(alpha: 0.25) : color,
                      borderRadius: AppDimensions.controlRadius,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: AppDimensions.space32 + AppDimensions.space8,
      width: double.infinity,
      child: ExcludeSemantics(
        child: CustomPaint(
          painter: _ActivityLine(
            values: values,
            peak: peak,
            color: color,
            gridColor: context.colors.outlineVariant,
          ),
        ),
      ),
    );
  }
}

class _ActivityLine extends CustomPainter {
  const _ActivityLine({
    required this.values,
    required this.peak,
    required this.color,
    required this.gridColor,
  });

  final List<int> values;
  final int peak;
  final Color color, gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= AppDimensions.space8) return;
    final plot = (Offset.zero & size).deflate(AppDimensions.space8 / 2);
    final grid = Paint()..color = gridColor;
    for (final y in [plot.top, plot.center.dy, plot.bottom]) {
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
    }

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = plot.left + plot.width * i / (values.length - 1);
      final y = plot.bottom - plot.height * values[i] / peak;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_ActivityLine oldDelegate) =>
      peak != oldDelegate.peak ||
      color != oldDelegate.color ||
      gridColor != oldDelegate.gridColor ||
      !listEquals(values, oldDelegate.values);
}
