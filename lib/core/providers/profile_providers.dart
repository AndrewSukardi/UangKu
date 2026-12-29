import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/assets/profile_avatars.dart';

import 'app_preferences.dart';

final profileNameProvider = Provider<String>((ref) {
  final name = ref.watch(settingProvider(profileNameKey))?.trim();
  ref.watch(appLanguageProvider);
  return name == null || name.isEmpty ? tr('Guest') : name;
});

final profilePortraitProvider = Provider<ProfilePortrait>((ref) {
  final stored = ref.watch(settingProvider(profileAvatarKey));
  return ProfilePortrait.values.asNameMap()[stored] ?? ProfilePortrait.bear;
});

enum AppAppearance {
  system(ThemeMode.system, 'System'),
  light(ThemeMode.light, 'Light'),
  dark(ThemeMode.dark, 'Dark'),
  glassDark(ThemeMode.dark, 'Glass Dark');

  const AppAppearance(this.mode, this.label);
  final ThemeMode mode;
  final String label;
  bool get isGlass => this == glassDark;
}

final appAppearanceProvider = Provider<AppAppearance>((ref) {
  final stored = ref.watch(settingProvider(appThemeModeKey));
  if (stored == 'glassLight') return AppAppearance.light;
  return AppAppearance.values.asNameMap()[stored] ?? AppAppearance.system;
});

final appThemeModeProvider = Provider<ThemeMode>(
  (ref) => ref.watch(appAppearanceProvider).mode,
);
