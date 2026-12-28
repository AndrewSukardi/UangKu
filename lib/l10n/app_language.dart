import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'messages.dart';

enum AppLanguage {
  english(Locale('en'), 'English'),
  indonesian(Locale('id'), 'Bahasa Indonesia'),
  simplifiedChinese(
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    '简体中文',
  );

  const AppLanguage(this.locale, this.label);

  final Locale locale;
  final String label;

  static final supportedLocales = values
      .map((language) => language.locale)
      .toList(growable: false);
}

extension LocalizedText on BuildContext {
  // Subscribe the widget to locale changes, including offstage navigation tabs.
  String tr(String message, [List<Object?> args = const []]) =>
      _translate(Localizations.localeOf(this).languageCode, message, args);
}

// Used by form validators, formatters and notifications outside the widget tree.
String get appLocaleName => Intl.defaultLocale ?? 'en';
bool get isChinese => Intl.shortLocale(appLocaleName) == 'zh';

String tr(String message, [List<Object?> args = const []]) =>
    _translate(Intl.shortLocale(appLocaleName), message, args);

final _placeholder = RegExp(r'\{(\d+)\}');

// Data-layer validation errors use stable English text regardless of the UI.
String localizedError(Object error) {
  final message = switch (error) {
    StateError e => e.message,
    ArgumentError e => e.message?.toString() ?? '',
    _ => error.toString(),
  };
  for (final template in const [
    'Choose a wallet in {0}.',
    'Choose wallets in {0}.',
    'Choose an active {0} wallet for the repayment.',
    'Select an open {0} to record this payment',
  ]) {
    final parts = template.split('{0}');
    if (message.startsWith(parts.first) && message.endsWith(parts.last)) {
      final value = message.substring(
        parts.first.length,
        message.length - parts.last.length,
      );
      return tr(template, [tr(value)]);
    }
  }
  return tr(message);
}

String _translate(String language, String message, List<Object?> args) {
  final entry = translations[message];
  final template = switch (language) {
    'id' => entry?.$1 ?? message,
    'zh' => entry?.$2 ?? message,
    _ => message,
  };
  if (args.isEmpty) return template;
  return template.replaceAllMapped(
    _placeholder,
    (match) => args[int.parse(match[1]!)].toString(),
  );
}
