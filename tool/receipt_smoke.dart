// Run with flutter run -t tool/receipt_smoke.dart on an Android or iOS device.
// Exercises the native model without requiring a real receipt or gallery access.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:UangKu/services/receipt_parser.dart';
import 'package:UangKu/services/receipt_scanner.dart';
import 'package:UangKu/services/transaction_photo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
    final painter = TextPainter(
      text: const TextSpan(
        text:
            'KOPI PAGI\n29/12/2026 14:35\nLatte            60.000\n'
            'PPN                 6.000\nGrand Total   Rp 66.000\n'
            'Tunai          100.000\nKembali        34.000',
        style: TextStyle(color: Colors.black, fontSize: 48, height: 1.6),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, const Offset(40, 40));
    painter.dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(850, 650);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final jpeg = await compressPhoto(
      await ui.ImmutableBuffer.fromUint8List(data!.buffer.asUint8List()),
    );
    final text = await readAttachedReceipt(jpeg, readReceipt);
    final details = parseReceipt(
      text,
      currency: 'IDR',
      minorUnit: 0,
      currentDate: DateTime(2026),
    );
    final ok =
        details.amountMinor == 66000 &&
        details.category == 'Coffee' &&
        details.date == DateTime(2026, 12, 29, 14, 35);
    final message = 'Receipt OCR ${ok ? "PASS" : "FAIL"}\n$text';
    debugPrint(message);
    runApp(
      MaterialApp(
        home: Scaffold(body: Center(child: Text(message))),
      ),
    );
  } catch (error, stack) {
    debugPrint('Receipt OCR ERROR $error\n$stack');
    rethrow;
  }
}
