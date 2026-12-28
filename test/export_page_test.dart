import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/settings/export_page.dart';
import 'package:UangKu/theme/app_theme.dart';

void main() {
  testWidgets('wallet selection, progress and save picker for both formats', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      for (final name in ['Savings', 'Cash']) {
        final id = await db.walletsDao.addWallet(
          name: name,
          type: WalletType.cash,
          currency: 'IDR',
        );
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: id,
          amountMinor: 10000,
          occurredAt: DateTime.now(),
        );
      }
    });
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.andrew.uangku/backups');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return calls.length == 1 ? null : 'Files';
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const ExportPage()),
      ),
    );
    await tester.pumpAndSettle();

    final save = find.text('Choose where to save');
    await tester.tap(find.text('All wallets'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Cash'));
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();

    Future<void> export(String format) async {
      await tester.tap(save);
      await tester.pump();
      expect(find.text('Creating $format…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      for (var i = 0; i < 150 && save.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 15));
      }
      await tester.pumpAndSettle();
      expect(calls.last.method, 'save');
      expect(calls.last.arguments['local'], isNull);
      expect(
        calls.last.arguments['name'],
        endsWith('.${format.toLowerCase()}'),
      );
    }

    await export('CSV');
    expect(calls.single.arguments['mimeType'], 'text/csv');
    final text = utf8.decode(calls.single.arguments['bytes'] as Uint8List);
    expect(text, contains('Cash'));
    expect(text, isNot(contains('Savings')));
    expect(find.text('CSV saved'), findsNothing);

    await tester.tap(find.text('PDF'));
    await tester.pumpAndSettle();
    await export('PDF');
    expect(calls.last.arguments['mimeType'], 'application/pdf');
    expect(find.text('PDF saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
