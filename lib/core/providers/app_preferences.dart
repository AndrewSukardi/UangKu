import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const profileNameKey = 'profile_name';
const setupKey = 'first_setup';
const profileAvatarKey = 'profile_avatar';
const appThemeModeKey = 'theme_mode';
const appLanguageKey = 'app_language';
const timeFormatKey = 'time_format';
const defaultCurrencyKey = 'default_currency';
const walletOpeningModeKey = 'wallet_opening_mode';
const lastWalletKey = 'last_wallet';
const pinnedWalletKey = 'pinned_wallet';
const savedLoanPeopleKey = 'saved_loan_people';

enum WalletOpeningMode { last, pinned }

enum AppTimeFormat {
  hour24('24-hour', 'HH:mm'),
  hour12('12-hour', 'h:mm a');

  const AppTimeFormat(this._label, this.pattern);

  final String _label, pattern;
  String get label => tr(_label);

  String format(DateTime date) => DateFormat(
    this == hour12 && isChinese ? 'ah:mm' : pattern,
    appLocaleName,
  ).format(date);

  String dateAndTime(DateTime date) =>
      '${DateFormat.yMMMd(appLocaleName).format(date)} ${format(date)}';
}

const portablePreferenceKeys = {
  setupKey,
  profileNameKey,
  profileAvatarKey,
  appThemeModeKey,
  appLanguageKey,
  timeFormatKey,
  defaultCurrencyKey,
  walletOpeningModeKey,
  lastWalletKey,
  pinnedWalletKey,
  savedLoanPeopleKey,
  'first_day_of_week',
};

const localBackupKey = 'last_local_backup';
const cloudBackupKey = 'last_cloud_backup';
const _preferenceKeys = {
  ...portablePreferenceKeys,
  localBackupKey,
  cloudBackupKey,
};

final appPreferencesStorageProvider = Provider<SharedPreferencesAsync>(
  (ref) => SharedPreferencesAsync(),
);

final appPreferencesProvider =
    NotifierProvider<AppPreferences, Map<String, String>>(AppPreferences.new);

final settingProvider = Provider.family<String?, String>((ref, key) {
  return ref.watch(appPreferencesProvider.select((settings) => settings[key]));
});

final appLanguageProvider = Provider<AppLanguage>((ref) {
  final value = ref.watch(settingProvider(appLanguageKey));
  return AppLanguage.values.asNameMap()[value] ?? AppLanguage.english;
});

final timeFormatProvider = Provider<AppTimeFormat>((ref) {
  final value = ref.watch(settingProvider(timeFormatKey));
  return AppTimeFormat.values.asNameMap()[value] ?? AppTimeFormat.hour24;
});

final walletOpeningModeProvider = Provider<WalletOpeningMode>((ref) {
  final mode = ref.watch(settingProvider(walletOpeningModeKey));
  return mode == WalletOpeningMode.pinned.name
      ? WalletOpeningMode.pinned
      : WalletOpeningMode.last;
});

class AppPreferences extends Notifier<Map<String, String>> {
  Future<void>? _pendingWrite;

  @override
  Map<String, String> build() => const {};

  Future<Map<String, String>> snapshot() async {
    await _pendingWrite;
    return {
      for (final key in portablePreferenceKeys)
        if (state[key] case final String value) key: value,
    };
  }

  Future<void> replacePortable(Map<String, String> values) async {
    await _pendingWrite;
    final storage = ref.read(appPreferencesStorageProvider);
    for (final key in portablePreferenceKeys) {
      final value = values[key];
      if (value == null) {
        await storage.remove(key);
      } else {
        await storage.setString(key, value);
      }
    }
    await load();
  }

  Future<void> load() async {
    final storage = ref.read(appPreferencesStorageProvider);
    final stored = await storage.getAll(allowList: _preferenceKeys);
    state = Map.unmodifiable({
      for (final key in _preferenceKeys)
        if (stored[key] case final String value) key: value,
    });
  }

  Future<void> set(String key, String value) => _write(key, () => value);

  Future<void> update(String key, String Function(String?) change) =>
      _write(key, () => change(state[key]));

  Future<void> _write(String key, String Function() valueForWrite) async {
    final storage = ref.read(appPreferencesStorageProvider);
    final pending = _pendingWrite;
    final write = () async {
      await pending?.then<void>((_) {}, onError: (Object _, StackTrace _) {});
      final value = valueForWrite();
      await storage.setString(key, value);
      if (ref.mounted) state = Map.unmodifiable({...state, key: value});
    }();
    _pendingWrite = write;
    try {
      await write;
    } finally {
      if (identical(_pendingWrite, write)) _pendingWrite = null;
    }
  }
}
