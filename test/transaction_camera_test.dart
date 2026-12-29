import 'dart:io';

import 'package:camera/camera.dart' show CameraException, FlashMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'package:UangKu/features/page/transaction_camera.dart';
import 'package:UangKu/services/receipt_alignment.dart';
import 'package:UangKu/services/transaction_photo.dart';
import 'package:UangKu/theme/app_theme.dart';

// A tapered piece of paper with a slanted stripe representing printed text.
img.Image _receipt() {
  final image = img.Image(width: 300, height: 400);
  for (final p in image) {
    final y = p.y - p.x / 5;
    final inside = y >= 25 && y <= 305 && (p.x - 150).abs() < 70 + y / 10;
    final ink = y >= 155 && y < 163 && (p.x - 150).abs() < 65;
    final light = inside && !ink ? 235 : 35;
    p.setRgb(light, light, light);
  }
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only permission denials direct the user to settings', () {
    for (final code in [
      'CameraAccessDenied',
      'CameraAccessDeniedWithoutPrompt',
    ]) {
      expect(
        cameraStartupMessage(CameraException(code, null)),
        contains('Settings'),
      );
    }
    expect(
      cameraStartupMessage(PlatformException(code: 'channel-error')),
      contains('Update'),
    );
    expect(cameraStartupMessage(MissingPluginException()), contains('Update'));
    expect(
      cameraStartupMessage(CameraException('CameraAccessRestricted', null)),
      contains('restricted'),
    );
    expect(
      cameraStartupMessage(StateError('No cameras')),
      isNot(contains('Settings')),
    );
  });

  test('perspective correction levels text and removes the desk', () {
    final aligned = straightenReceipt(_receipt())!;
    expect(aligned.width, inInclusiveRange(190, 218));
    expect(aligned.height, inInclusiveRange(275, 302));
    int firstInk(int x) {
      for (var y = 30; y < aligned.height - 30; y++) {
        if (aligned.getPixel(x, y).r < 100) return y;
      }
      fail('The printed line was cropped out');
    }

    expect(firstInk(50), closeTo(firstInk(aligned.width - 50), 3));
    for (final x in [8, aligned.width - 8]) {
      for (final y in [8, aligned.height - 8]) {
        expect(aligned.getPixel(x, y).r, greaterThan(200));
      }
    }
  });

  test('unclear, small or clipped outlines keep the original framing', () {
    expect(receiptCorners(120, 160, (x, y) => x < 80 ? 185 : 200), isNull);
    expect(
      receiptCorners(120, 160, (x, y) => x < 100 && y > 30 ? 245 : 30),
      isNull,
    );
    expect(
      receiptCorners(120, 160, (x, y) => (x - 60).abs() < 5 ? 245 : 30),
      isNull,
    );
  });

  test(
    'camera scan reads and attaches the same crop, then clears the temporary copy',
    () async {
      final dir = await Directory.systemTemp.createTemp('camera-test-');
      final file = File('${dir.path}/camera.jpg');
      addTearDown(() async {
        if (await file.exists()) await file.delete();
        await dir.delete();
      });
      await file.writeAsBytes(img.encodeJpg(_receipt()));
      late File scanned;
      late img.Image input;
      final result = await prepareTransactionPhoto(
        XFile(file.path),
        alignReceipt: true,
        onOriginal: (path) async {
          scanned = File(path);
          input = img.decodeJpg(await scanned.readAsBytes())!;
        },
      );
      expect(scanned.path, isNot(file.path));
      expect(await scanned.exists(), isFalse);
      final attached = img.decodeJpg(result)!;
      expect(attached.width, lessThan(220));
      expect(attached.width, input.width);
      expect(attached.height, input.height);
      expect(result.length, lessThanOrEqualTo(maxPhotoBytes));
    },
  );

  test('the completed batch keeps OCR in order and excludes removed shots', () {
    final first = Uint8List.fromList([1]);
    final last = Uint8List.fromList([3]);
    final shots = <CameraShot>[
      (jpeg: first, text: 'Merchant'),
      (jpeg: Uint8List.fromList([2]), text: 'Deleted receipt'),
      (jpeg: last, text: 'Total 7'),
    ]..removeAt(1);
    final result = CameraResult(shots);
    expect(result.photos, [first, last]);
    expect(result.text, 'Merchant\nTotal 7');
    expect(CameraResult([(jpeg: first, text: null)]).text, isNull);
  });

  testWidgets(
    'scan guide responds to detection and camera controls work on small screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      var flips = 0, saved = 0;
      var flash = FlashMode.auto;
      final photos = <Uint8List>[];
      final jpeg = img.encodeJpg(_receipt());
      Future<void> show({bool scan = true, bool detected = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: CameraView(
              scan: scan,
              detected: detected,
              busy: false,
              flash: flash,
              preview: const SizedBox.expand(),
              setFlash: (mode) => flash = mode,
              flip: () => flips++,
              capture: () => photos.add(jpeg),
              gallery: () => photos.add(Uint8List.fromList(jpeg)),
              photos: List.of(photos),
              atLimit: photos.length == 3,
              onChanged: (remaining) => photos
                ..clear()
                ..addAll(remaining),
              finish: () => saved = photos.length,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      expect(find.text('Align receipt inside the frame'), findsOneWidget);
      await show(detected: true);
      expect(find.text('Receipt detected'), findsOneWidget);
      expect(
        find.byTooltip('Choose from gallery').hitTestable(),
        findsOneWidget,
      );
      expect(find.byTooltip('Done'), findsNothing);
      expect(
        tester.getCenter(find.byTooltip('Switch camera')).dy,
        tester.getCenter(find.byTooltip('Flash auto')).dy,
      );
      for (final (current, next, value) in [
        ('Flash auto', 'Flash on', FlashMode.always),
        ('Flash on', 'Flash off', FlashMode.off),
        ('Flash off', 'Flash auto', FlashMode.auto),
      ]) {
        await tester.tap(find.byTooltip(current));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<FlashMode>, next),
        );
        await tester.pumpAndSettle();
        expect(flash, value);
        await show();
      }
      await tester.tap(find.byTooltip('Switch camera'));
      await tester.tap(find.byTooltip('Take a photo'));
      expect((flips, photos.length), (1, 1));
      await show(scan: false);
      expect(find.text('Align receipt inside the frame'), findsNothing);
      expect(find.text('Receipt detected'), findsNothing);
      expect(find.text('1 photo'), findsOneWidget);
      expect(find.byTooltip('Done'), findsOneWidget);
      expect(tester.getCenter(find.byTooltip('Take a photo')).dx, 160);
      await tester.tap(find.byTooltip('Choose from gallery'));
      await show();
      expect(find.text('2 photos'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byTooltip('Take a photo'));
      await show();
      expect(find.text('3 attached · Limit reached'), findsOneWidget);
      await tester.tap(find.byTooltip('Take a photo'));
      expect(photos.length, 3);
      await tester.tap(find.text('3 attached · Limit reached'));
      await tester.pumpAndSettle();
      expect(find.text('Manage photos'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove photo').last);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await show();
      await tester.tap(find.byTooltip('Done'));
      expect(saved, 2);
      await tester.tap(find.text('2 photos'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Remove photo').first);
        await tester.pumpAndSettle();
      }
      await show();
      expect(find.byTooltip('Done'), findsNothing);
      expect(find.byType(Badge), findsNothing);
    },
  );
}
