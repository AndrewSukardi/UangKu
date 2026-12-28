import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/messages.dart';
import 'package:UangKu/main.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/router.dart';

class _Storage extends Fake implements SharedPreferencesAsync {
  final values = <String, Object?>{profileNameKey: 'Save {0}'};

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    for (final entry in values.entries)
      if (allowList == null || allowList.contains(entry.key))
        entry.key: entry.value,
  };

  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

void main() {
  setUp(() => initializeDateFormatting());
  tearDown(() => Intl.defaultLocale = null);

  test(
    'translations preserve all placeholders and never translate arguments',
    () {
      final pattern = RegExp(r'\{\d+\}');
      List<String> slots(String s) =>
          pattern.allMatches(s).map((m) => m[0]!).toList()..sort();
      translations.forEach((key, values) {
        for (final value in [values.$1, values.$2]) {
          expect(value.trim(), isNotEmpty, reason: key);
          expect(slots(value), slots(key), reason: key);
        }
      });
      Intl.defaultLocale = 'zh';
      expect(tr('{0} receives', ['Save {1}']), 'Save {1} 到账');
    },
  );

  testWidgets('language switches in place, updates other pages and persists', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PackageInfo.setMockInitialValues(
      appName: 'UangKu',
      packageName: 'test.uangku',
      version: '1.2.3',
      buildNumber: '4',
      buildSignature: '',
    );
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    final storage = _Storage();
    final overrides = [
      appDatabaseProvider.overrideWithValue(db),
      appPreferencesStorageProvider.overrideWithValue(storage),
    ];
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    await container.read(appPreferencesProvider.notifier).load();
    router.go('/more');
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const MyApp()),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      // Don't scroll the profile offscreen when Language is already visible.
      if (target.hitTestable().evaluate().isEmpty) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
      }
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('App settings');
    await tap('Language');
    await tap('Bahasa Indonesia');
    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('Save {0}'), findsOneWidget);
    expect(find.text('Format waktu'), findsOneWidget);
    expect(find.text('Ekspor transaksi'), findsOneWidget);
    expect(DateFormat.MMMM().format(DateTime(2026, 12)), 'Desember');
    expect(storage.values[appLanguageKey], AppLanguage.indonesian.name);
    Navigator.of(tester.element(find.text('Bahasa'))).pop();
    await tester.pumpAndSettle();
    for (final path in ['/home', '/wallet', '/analytics', '/more']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: path);
    }
    await tap('Pengaturan aplikasi');
    await tap('Bahasa');
    await tap('简体中文');
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('时间格式'), findsOneWidget);
    final context = tester.element(find.text('语言'));
    expect(Localizations.localeOf(context).scriptCode, 'Hans');
    expect(MaterialLocalizations.of(context).cancelButtonLabel, '取消');
    final restarted = ProviderContainer(overrides: overrides);
    addTearDown(restarted.dispose);
    await restarted.read(appPreferencesProvider.notifier).load();
    expect(restarted.read(appLanguageProvider), AppLanguage.simplifiedChinese);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(find.text('应用设置'), findsOneWidget);
    for (final path in ['/home', '/wallet', '/analytics', '/more']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: path);
    }
    await tap('应用设置');
    await tap('货币');
    expect(find.text('基准货币'), findsOneWidget);
    Navigator.of(tester.element(find.text('基准货币'))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('设置'))).pop();
    await tester.pumpAndSettle();
    final form = TransactionPage.open(tester.element(find.text('应用设置')));
    await tester.pumpAndSettle();
    expect(find.text('添加交易'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    expect(find.text('收入'), findsOneWidget);
    Navigator.of(tester.element(find.text('添加交易'))).pop();
    await tester.pumpAndSettle();
    await form;
    await tap('应用设置');
    await tap('语言');
    await tap('English');
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Save {0}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
