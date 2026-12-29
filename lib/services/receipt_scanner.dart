import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

typedef ReceiptReader = Future<String> Function(String path);

final receiptReaderProvider = Provider<ReceiptReader?>(
  (ref) => Platform.isAndroid || Platform.isIOS ? readReceipt : null,
);

Future<String> readReceipt(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    final rows = receiptRows([
      for (final block in result.blocks)
        for (final line in block.lines)
          (text: line.text, box: line.boundingBox),
    ]);
    return rows.isEmpty ? result.text.trim() : rows;
  } finally {
    await recognizer.close();
  }
}

// ML Kit often returns the labels and the right-aligned prices in separate
// blocks. Join lines on the same baseline before looking for a labeled total.
String receiptRows(List<({String text, Rect box})> lines) {
  lines.sort((a, b) => a.box.center.dy.compareTo(b.box.center.dy));
  final rows = <List<({String text, Rect box})>>[];
  for (final line in lines) {
    if (line.text.trim().isEmpty) continue;
    final previous = rows.lastOrNull?.first.box;
    if (previous == null ||
        (previous.center.dy - line.box.center.dy).abs() >
            math.min(previous.height, line.box.height) * 0.55) {
      rows.add([]);
    }
    rows.last.add(line);
  }
  return rows
      .map((row) {
        row.sort((a, b) => a.box.left.compareTo(b.box.left));
        return row.map((line) => line.text.trim()).join(' ');
      })
      .join('\n');
}

Future<String> readAttachedReceipt(Uint8List jpeg, ReceiptReader reader) async {
  // InputImage.fromBytes expects raw camera pixels, not a JPEG.
  final temp = await (await getTemporaryDirectory()).createTemp('receipt-');
  try {
    final file = await File('${temp.path}/receipt.jpg').writeAsBytes(jpeg);
    return await reader(file.path);
  } finally {
    await temp.delete(recursive: true);
  }
}
