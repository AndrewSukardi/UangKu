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

final appThemeModeProvider = Provider<ThemeMode>((ref) {
  return switch (ref.watch(settingProvider(appThemeModeKey))) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
});
