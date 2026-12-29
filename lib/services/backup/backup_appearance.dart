import 'package:flutter/services.dart';

import '../app_appearance.dart';

/// Optional native preferences. Older files and unsupported platforms can
/// omit either value without resetting the receiving device's settings.
class BackupAppearance {
  const BackupAppearance({this.icon, this.privacy});

  final LauncherIcon? icon;
  final bool? privacy;

  static Future<BackupAppearance> capture() async => BackupAppearance(
    icon: await readLauncherIcon(),
    privacy: await readPrivacyScreen(),
  );

  factory BackupAppearance.parse(Object? data) {
    if (data == null) return const BackupAppearance();
    if (data is! Map) throw const FormatException();
    final icon = data['icon'] == 'glass' ? 'aqua' : data['icon'];
    final privacy = data['privacy'];
    if (privacy != null && privacy is! bool) throw const FormatException();
    return BackupAppearance(
      icon: icon == null
          ? null
          : LauncherIcon.values.asNameMap()[icon] ??
                (throw const FormatException()),
      privacy: privacy as bool?,
    );
  }

  Map<String, Object> toJson() => {'icon': ?icon?.name, 'privacy': ?privacy};

  // A platform can refuse an icon change even after reporting support.
  // Report that separately from the already committed financial data.
  Future<bool> apply() async {
    var complete = true;
    try {
      // A backup must never switch off the receiving phone's privacy screen.
      if (privacy == true && await readPrivacyScreen() == false) {
        await setPrivacyScreen(true);
      }
    } on PlatformException {
      complete = false;
    }
    if (icon case final desired?) {
      try {
        final current = await readLauncherIcon();
        if (current != null && current != desired) {
          await setLauncherIcon(desired);
        }
      } on PlatformException {
        complete = false;
      }
    }
    return complete;
  }
}
