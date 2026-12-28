import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';

class DashedButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap; // null = disabled
  final IconData icon;

  const DashedButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = PhosphorIconsBold.plus,
  });

  @override
  Widget build(BuildContext context) {
    final gray = context.colors.onSurfaceVariant;
    final color = onTap == null
        ? gray.withValues(alpha: 0.5)
        : context.extra.primaryAction;

    return Pressable(
      onTap: onTap,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: DashedBorderPainter(color: gray.withValues(alpha: 0.6)),
          child: Container(
            height: 52,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppDimensions.iconSize, color: color),
                const SizedBox(width: AppDimensions.space8),
                Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.w600, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashedBorderPainter extends CustomPainter {
  final Color color;
  DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = const StadiumBorder().getOuterPath(
      (Offset.zero & size).deflate(paint.strokeWidth / 2),
    );
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) => old.color != color;
}
