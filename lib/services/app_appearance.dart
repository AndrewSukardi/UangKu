import 'package:UangKu/l10n/app_language.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('com.andrew.uangku/appearance');

typedef LaunchArtwork = ({ui.Image image, double dimension});

/// Decode the actual native launch asset before Flutter submits its first frame.
Future<LaunchArtwork?> loadLaunchArtwork() async {
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final accessibility = dispatcher.accessibilityFeatures;
  if (accessibility.disableAnimations || accessibility.accessibleNavigation) {
    return null;
  }
  try {
    final Uint8List png;
    final double scale;
    var systemSplash = false;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final data = await _channel.invokeMapMethod<String, Object?>(
        'getLaunchArtwork',
      );
      if (data == null) return null;
      png = data['png'] as Uint8List;
      scale = (data['scale'] as num).toDouble();
      systemSplash = data['systemSplash'] == true;
    } else {
      final dpr = dispatcher.implicitView?.devicePixelRatio ?? 1;
      scale = dpr.ceil().clamp(1, 4).toDouble();
      final theme = dispatcher.platformBrightness.name;
      final data = await rootBundle.load(
        'web/splash/img/$theme-${scale.toInt()}x.png',
      );
      png = Uint8List.sublistView(data);
    }
    final image = await decodeImageFromList(png);
    // Android 12+ reserves 288dp for the unmasked canvas. Elsewhere the
    // generated PNG's intrinsic size includes the generator's pixel rounding.
    return (
      image: image,
      dimension: systemSplash ? 288.0 : image.width / scale,
    );
  } catch (error) {
    debugPrint('Could not load launch artwork: $error');
    return null;
  }
}

enum LauncherIcon {
  white('White', Colors.white),
  aqua('Aqua', Color(0xFF55BEC5)),
  midnight('Midnight', Color(0xFF1D2945));

  const LauncherIcon(this._label, this.background);

  final String _label;
  String get label => tr(_label);
  final Color background;
}

Future<void> syncNativeSplashTheme(ThemeMode mode) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _channel.invokeMethod<void>('setTheme', mode.name);
  } on MissingPluginException {
    // The Flutter theme also works in builds without the native channel.
  } on PlatformException catch (error) {
    debugPrint('Could not update the Android launch theme: ${error.code}');
  }
}

Future<LauncherIcon?> readLauncherIcon() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return null;
  }
  try {
    final name = await _channel.invokeMethod<String>('getIcon');
    return switch (name) {
      'white' => LauncherIcon.white,
      'aqua' => LauncherIcon.aqua,
      'midnight' => LauncherIcon.midnight,
      _ => null,
    };
  } on MissingPluginException {
    return null;
  }
}

// Native settings can change from Settings or while a restore dialog is open.
final appearanceRevision = ValueNotifier<int>(0);

Future<void> setLauncherIcon(LauncherIcon icon) async {
  await _channel.invokeMethod<void>('setIcon', icon.name);
  appearanceRevision.value++;
}

// Keep the native store authoritative so protection works before Flutter draws.
Future<bool?> readPrivacyScreen() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return null;
  }
  try {
    return await _channel.invokeMethod<bool>('getPrivacyScreen');
  } on MissingPluginException {
    return null;
  }
}

Future<void> setPrivacyScreen(bool enabled) async {
  await _channel.invokeMethod<void>('setPrivacyScreen', enabled);
  appearanceRevision.value++;
}
