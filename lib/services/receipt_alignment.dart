import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:image/image.dart' as img;

/// Clockwise corners, in source pixels. Sample only luminance so live YUV
/// frames and the orientation-corrected capture use the same detector.
List<Offset>? receiptCorners(
  int width,
  int height,
  int Function(int, int) luma,
) {
  final step = math.max(1, (math.max(width, height) / 160).ceil());
  final w = width ~/ step;
  final h = height ~/ step;
  if (w < 12 || h < 12) return null;
  final pixels = Uint8List(w * h);
  final histogram = Uint32List(256);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final value = luma(x * step, y * step);
      pixels[y * w + x] = value;
      histogram[value]++;
    }
  }
  int percentile(int rank) {
    for (var i = 0; i < histogram.length; i++) {
      rank -= histogram[i];
      if (rank <= 0) return i;
    }
    return 255;
  }

  final dark = percentile(pixels.length ~/ 10);
  final paper = percentile(pixels.length * 9 ~/ 10);
  if (paper - dark < 36) return null;
  final cutoff = (paper * 2 + dark) ~/ 3;

  // Find connected patches of bright paper. Reject anything cut off by
  // the frame, too small, or whose outline doesn't fit four straight sides.
  final queue = Int32List(pixels.length);
  var best = pixels.length ~/ 10;
  List<Offset>? result;
  for (var start = 0; start < pixels.length; start++) {
    if (pixels[start] < cutoff) continue;
    var count = 0;
    void add(int index) {
      if (pixels[index] < cutoff) return;
      pixels[index] = 0;
      queue[count++] = index;
    }

    add(start);
    var clipped = false;
    var minSum = w + h, maxSum = 0, minDiff = w, maxDiff = -h;
    final corners = List.filled(4, Offset.zero);
    for (var i = 0; i < count; i++) {
      final index = queue[i];
      final x = index % w;
      final y = index ~/ w;
      if (x == 0 || x == w - 1 || y == 0 || y == h - 1) clipped = true;
      if (x > 0) add(index - 1);
      if (x < w - 1) add(index + 1);
      if (y > 0) add(index - w);
      if (y < h - 1) add(index + w);
      final point = Offset(x.toDouble(), y.toDouble());
      if (x + y < minSum) {
        minSum = x + y;
        corners[0] = point;
      }
      if (x - y > maxDiff) {
        maxDiff = x - y;
        corners[1] = point;
      }
      if (x + y > maxSum) {
        maxSum = x + y;
        corners[2] = point;
      }
      if (x - y < minDiff) {
        minDiff = x - y;
        corners[3] = point;
      }
    }
    if (clipped || count <= best) continue;
    final sides = [
      for (var i = 0; i < 4; i++) corners[(i + 1) % 4] - corners[i],
    ];
    var area = 0.0;
    var valid = true;
    for (var i = 0; i < 4; i++) {
      final a = sides[i], b = sides[(i + 1) % 4];
      final length = a.distance;
      if (length < 8 ||
          length > 1.55 * sides[(i + 2) % 4].distance ||
          _cross(a, b) < 0.78 * length * b.distance) {
        valid = false;
        break;
      }
      area += _cross(corners[i], a) / 2;
    }
    if (!valid || count < area * .68 || count > area * 1.16) continue;
    best = count;
    result = [for (final p in corners) p * step.toDouble()];
  }
  return result;
}

double _cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;

/// Map a rectangle back onto the photographed plane. The perspective
/// denominator keeps printed lines straight even when opposite sides differ.
img.Image? straightenReceipt(img.Image source) {
  final corners = receiptCorners(source.width, source.height, (x, y) {
    final p = source.getPixel(x, y);
    return (p.r * .299 + p.g * .587 + p.b * .114).round();
  });
  if (corners == null) return null;
  final [tl, tr, br, bl] = corners;
  final width = math.max((tr - tl).distance, (br - bl).distance).round();
  final height = math.max((bl - tl).distance, (br - tr).distance).round();
  final u = tr - br, v = bl - br, delta = tl - tr + br - bl;
  final det = _cross(u, v);
  if (det.abs() < 1) return null;
  final g = _cross(delta, v) / det, h = _cross(u, delta) / det;
  final a = tr * (1 + g) - tl, b = bl * (1 + h) - tl;
  // Retain a small margin for the sampling grid and faint paper edges.
  final pad = (math.max(source.width, source.height) / 160).ceil();
  final out = img.Image(width: width + 2 * pad, height: height + 2 * pad);
  for (var y = 0; y < out.height; y++) {
    final j = (y - pad) / (height - 1);
    for (var x = 0; x < out.width; x++) {
      final i = (x - pad) / (width - 1);
      final z = g * i + h * j + 1;
      final sx = (a.dx * i + b.dx * j + tl.dx) / z;
      final sy = (a.dy * i + b.dy * j + tl.dy) / z;
      out.setPixel(
        x,
        y,
        source.getPixelLinear(
          sx.clamp(0, source.width - 1.0).toDouble(),
          sy.clamp(0, source.height - 1.0).toDouble(),
        ),
      );
    }
  }
  return out;
}
