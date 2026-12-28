import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// All paths use logo_resize.png's 642 by 642 coordinate system, including
/// its transparent padding. Each layer samples the same density-specific PNG.
class BearPainter extends CustomPainter {
  BearPainter(this.image, this.progress) : super(repaint: progress);

  final ui.Image image;
  final Animation<double> progress;

  static const _canvas = Rect.fromLTWH(0, 0, 642, 642);
  static const _brown = Color(0xff612911);
  static const _center = Offset(321.5, 381);
  final _paint = Paint()..filterQuality = FilterQuality.medium;

  void _logo(Canvas canvas) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      _canvas,
      _paint,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    double ease(double from, double to) =>
        Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0, 1));
    final open =
        ease(.06, .14) - ease(.365, .405) + ease(.425, .475) - ease(.745, .815);
    final roll =
        -ease(.145, .32) +
        2 * ease(.335, .61) -
        1.12 * ease(.625, .78) +
        .12 * ease(.78, .855);

    canvas.save();
    canvas.scale(size.width / 642);
    if (t <= .06 || t >= .855) {
      _logo(canvas);
    } else {
      _head(canvas, roll, open);

      canvas.save();
      canvas.clipRect(
        const Rect.fromLTRB(0, 317, 642, 642),
        doAntiAlias: false,
      );
      _logo(canvas);
      canvas.restore();

      if (t > .145) {
        _lap(canvas);
        _coin(canvas, roll);
        _paw(canvas, roll, left: true);
        _paw(canvas, roll, left: false);
      }
    }
    canvas.restore();
  }

  void _head(Canvas canvas, double roll, double open) {
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(0, 0, 642, 317), doAntiAlias: false);
    canvas.translate(321, 358);
    canvas.rotate(.074 * roll);
    canvas.translate(-321, -358);
    _logo(canvas);
    for (final x in [288.0, 355.0]) {
      // Replace the closed lid with adjacent fur at the same height.
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(
          x < 321 ? 264 : 368,
          250,
          10,
          16,
        ).scaleToImage(image.width),
        Rect.fromLTWH(x - 12, 250, 24, 16),
        _paint,
      );
      final eye = Offset(x + roll * open * 3, 262);
      final lid = Path()
        ..moveTo(eye.dx - 7.5, eye.dy)
        ..cubicTo(eye.dx - 6, 252, eye.dx + 6, 252, eye.dx + 7.5, eye.dy);
      canvas.drawPath(
        lid,
        Paint()
          ..color = _brown.withValues(alpha: 1 - open)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4.8,
      );
      canvas.drawOval(
        Rect.fromCenter(center: eye, width: 13, height: 17 * open),
        Paint()..color = const Color(0xff49200f),
      );
      canvas.drawCircle(
        eye + const Offset(-2, -3),
        2.5 * open,
        Paint()..color = const Color(0xfffff8dc),
      );
    }
    canvas.restore();
  }

  // Fill the area revealed when the coin rolls out from between the paws.
  void _lap(Canvas canvas) {
    final lap = Path()
      ..moveTo(245, 321)
      ..lineTo(398, 321)
      ..lineTo(398, 381)
      ..cubicTo(386, 385, 375, 386, 372, 406)
      ..lineTo(369, 436)
      ..quadraticBezierTo(321, 441, 274, 436)
      ..lineTo(271, 406)
      ..cubicTo(268, 386, 257, 385, 245, 381)
      ..close();
    canvas.drawPath(
      lap,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffb96a3e), Color(0xff984423)],
        ).createShader(lap.getBounds()),
    );
    final belly = Path()
      ..moveTo(282, 324)
      ..quadraticBezierTo(321, 336, 361, 324)
      ..cubicTo(386, 324, 381, 425, 321, 425)
      ..cubicTo(262, 425, 257, 324, 282, 324);
    canvas.drawPath(
      belly,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfffffcf1), Color(0xfff6cd9a)],
        ).createShader(belly.getBounds()),
    );
  }

  void _coin(Canvas canvas, double roll) {
    // Roll by the travelled arc length, with a little lift as it changes paws.
    final dx = roll * 31;
    canvas.save();
    canvas.translate(_center.dx + dx, _center.dy - 6 * roll.abs());
    canvas.rotate(dx / 58);
    canvas.translate(-_center.dx, -_center.dy);

    // Complete the two sections of rim hidden by the original paws.
    final bounds = Rect.fromCircle(center: _center, radius: 57);
    canvas.drawCircle(
      _center,
      57,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffffef92), Color(0xfff9ba2b), Color(0xfffa9717)],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      _center,
      57,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = _brown,
    );
    canvas.drawCircle(_center, 46, Paint()..color = const Color(0xffffdb58));
    canvas.drawCircle(
      _center,
      43,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfffac33a), Color(0xfff8b02b), Color(0xfff79419)],
        ).createShader(bounds),
    );
    // Preserve the original embossed face, dollar sign, arrows and highlights.
    canvas.clipPath(
      Path()
        ..moveTo(321, 328)
        ..quadraticBezierTo(295, 328, 280, 349)
        ..cubicTo(299, 368, 293, 382, 279, 389)
        ..lineTo(272, 393)
        ..cubicTo(281, 446, 362, 446, 371, 393)
        ..lineTo(364, 389)
        ..cubicTo(350, 382, 344, 368, 363, 349)
        ..quadraticBezierTo(348, 328, 321, 328)
        ..close(),
    );
    _logo(canvas);
    canvas.restore();
  }

  void _paw(Canvas canvas, double roll, {required bool left}) {
    canvas.save();
    // Pivot at the elbows. The receiving paw cups the rim as the other lets go.
    final elbow = left ? 248.0 : 395.0;
    canvas.translate(elbow + roll * 7, 348);
    canvas.rotate(-roll * .45);
    canvas.translate(-elbow, -348);
    if (!left) {
      canvas.translate(643, 0);
      canvas.scale(-1, 1);
    }
    canvas.clipPath(
      Path()
        ..moveTo(239, 324)
        ..quadraticBezierTo(248, 318, 260, 331)
        ..cubicTo(266, 351, 287, 347, 288, 368)
        ..cubicTo(291, 394, 252, 395, 233, 369)
        ..quadraticBezierTo(218, 348, 239, 324)
        ..close(),
    );
    if (!left) {
      canvas.translate(643, 0);
      canvas.scale(-1, 1);
    }
    _logo(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BearPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.progress != progress;
}

extension on Rect {
  Rect scaleToImage(int width) {
    final scale = width / 642;
    return Rect.fromLTWH(
      left * scale,
      top * scale,
      this.width * scale,
      height * scale,
    );
  }
}
