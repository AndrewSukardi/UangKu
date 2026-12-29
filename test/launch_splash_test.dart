import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/widgets/bear_painter.dart';
import 'package:UangKu/widgets/launch_splash.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.andrew.uangku/appearance');
  final messenger = binding.defaultBinaryMessenger;

  void mockArtwork(Uint8List png, double scale, {bool systemSplash = false}) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getLaunchArtwork');
      return {'png': png, 'scale': scale, 'systemSplash': systemSplash};
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets(
    'desktop launch artwork loads in both themes',
    (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      for (final brightness in Brightness.values) {
        dispatcher.platformBrightnessTestValue = brightness;
        final art = await tester.runAsync(loadLaunchArtwork);
        expect(art, isNotNull);
        expect(art!.dimension, closeTo(160, 1));
        art.image.dispose();
      }
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.windows,
    }),
  );

  test('native launch sizes preserve the generated PNG rounding', () async {
    for (final (density, scale, pixels) in [
      ('mdpi', 1.0, 160),
      ('hdpi', 1.5, 240),
      ('xhdpi', 2.0, 321),
      ('xxhdpi', 3.0, 481),
      ('xxxhdpi', 4.0, 642),
    ]) {
      final dir = 'android/app/src/main/res/drawable-$density';
      for (final system in [false, true]) {
        mockArtwork(
          File('$dir/splash.png').readAsBytesSync(),
          scale,
          systemSplash: system,
        );
        final art = (await loadLaunchArtwork())!;
        expect(art.image.width, pixels);
        expect(art.dimension, system ? 288.0 : pixels / scale);
        art.image.dispose();
      }
    }
  });

  testWidgets('the bear moves during setup and Home mounts before the fade', (
    tester,
  ) async {
    final png = File(
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@2x.png',
    ).readAsBytesSync();
    mockArtwork(png, 2);
    final art = await tester.runAsync(loadLaunchArtwork);
    final ready = Completer<void>();
    var taps = 0;
    await tester.pumpWidget(
      LaunchSplash(
        artwork: art!,
        prepareApp: () => ready.future,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => taps++,
        ),
      ),
    );
    final bear = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BearPainter,
    );
    // Measure the gold pixels in the rendered widget, including the real
    // controller and repaint notifications, rather than testing a tween.
    Future<double> coinCenter() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.ancestor(of: bear, matching: find.byType(RepaintBoundary)).first,
      );
      return (await tester.runAsync(() async {
        final frame = await boundary.toImage(pixelRatio: 2);
        final pixels = (await frame.toByteData())!;
        var sum = 0;
        var count = 0;
        for (var i = 0; i < pixels.lengthInBytes; i += 4) {
          if (pixels.getUint8(i) > 227 && pixels.getUint8(i + 2) < 98) {
            sum += (i ~/ 4) % frame.width;
            count++;
          }
        }
        frame.dispose();
        return sum / count;
      }))!;
    }

    expect(tester.getSize(bear), const Size.square(160.5));
    expect(tester.getCenter(bear), tester.getCenter(find.byType(LaunchSplash)));
    expect(find.byType(GestureDetector), findsNothing);
    final center = await coinCenter();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(await coinCenter(), lessThan(center - 8));
    expect(find.byType(GestureDetector), findsNothing);
    ready.complete();
    await tester.idle();
    await tester.pump();
    final app = tester.element(find.byType(GestureDetector));
    await tester.tapAt(tester.getCenter(bear));
    expect(taps, 0);
    await tester.pump(const Duration(milliseconds: 320));
    expect(await coinCenter(), greaterThan(center + 8));
    expect(bear, findsOneWidget);
    // At 670 ms the coin is on the right. Finish near 1.24 s overall.
    final frames = await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(frames, inInclusiveRange(35, 38));
    expect(bear, findsNothing);
    expect(tester.element(find.byType(GestureDetector)), same(app));
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
  });

  testWidgets('slow setup only needs the fade once it completes', (
    tester,
  ) async {
    final png = File(
      'android/app/src/main/res/drawable-hdpi/splash.png',
    ).readAsBytesSync();
    mockArtwork(png, 1.5, systemSplash: true);
    final art = await tester.runAsync(loadLaunchArtwork);
    final ready = Completer<void>();
    await tester.pumpWidget(
      LaunchSplash(
        artwork: art!,
        prepareApp: () => ready.future,
        child: const SizedBox(key: ValueKey('home')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('home')), findsNothing);
    expect(find.byKey(const ValueKey('launch-bear')), findsOneWidget);
    ready.complete();
    await tester.idle();
    await tester.pump();
    expect(find.byKey(const ValueKey('home')), findsOneWidget);
    final frames = await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(frames, lessThanOrEqualTo(11));
    expect(find.byKey(const ValueKey('launch-bear')), findsNothing);
  });

  testWidgets('skip startup animation for reduced motion', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    var requested = false;
    messenger.setMockMethodCallHandler(channel, (_) async {
      requested = true;
      return null;
    });
    expect(await loadLaunchArtwork(), isNull);
    expect(requested, isFalse);
  });
}
