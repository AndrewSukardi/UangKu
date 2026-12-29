import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/app_motion.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/more/more_page.dart';
import 'package:UangKu/main.dart';
import 'package:UangKu/router.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/reveal.dart';

void main() {
  setUp(() async {
    await initializeDateFormatting('en');
    PackageInfo.setMockInitialValues(
      appName: 'UangKu',
      packageName: 'test.uangku',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  test(
    'currency shortcuts have defaults and persist after reopening',
    () async {
      final dir = await Directory.systemTemp.createTemp('uangku-shortcuts-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/wallet.sqlite');
      Future<Map<String, String>> shortcuts(AppDatabase db) async => {
        for (final item in await db.select(db.currencies).get())
          item.code: item.zeroShortcut,
      };
      final original = AppDatabase(NativeDatabase(file));
      try {
        await createCashWallet(original);
        final defaults = await shortcuts(original);
        expect(defaults['IDR'], '000');
        expect(defaults['USD'], '00');
        await original.cycleZeroShortcut('IDR');
        await Future.wait([
          original.cycleZeroShortcut('USD'),
          original.cycleZeroShortcut('USD'),
        ]);
      } finally {
        await original.close();
      }
      final persisted = AppDatabase(NativeDatabase(file));
      addTearDown(persisted.close);
      final saved = await shortcuts(persisted);
      expect(saved['USD'], '0');
      expect(saved['IDR'], '0');
      expect(
        (await persisted.select(persisted.wallets).getSingle()).currency,
        'IDR',
      );
    },
  );

  testWidgets('More reveals tools together by row', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const MorePage()),
      ),
    );
    double opacity(String title) {
      final item = find.ancestor(
        of: find.text(title),
        matching: find.byType(Reveal),
      );
      final fade = find.descendant(
        of: item,
        matching: find.byType(FadeTransition),
      );
      return tester.widget<FadeTransition>(fade).opacity.value;
    }

    await tester.pump(AppMotion.stagger * 4);
    expect(opacity('Tools'), greaterThan(opacity('History')));
    expect(opacity('History'), greaterThan(opacity('All Debts')));
    expect(opacity('All Debts'), greaterThan(opacity('Categories')));
    expect(opacity('Categories'), opacity('Budgets'));
    expect(opacity('Budgets'), greaterThan(opacity('Loans')));
    expect(opacity('Loans'), opacity('Assets'));
    await tester.pumpAndSettle();
    expect(opacity('Assets'), 1);

    Rect card(String title) => tester.getRect(
      find.ancestor(of: find.text(title), matching: find.byType(InkWell)),
    );
    final history = card('History');
    final debts = card('All Debts');
    expect(history.left, debts.left);
    expect(history.right, debts.right);
    for (final (left, right) in [
      ('Categories', 'Budgets'),
      ('Loans', 'Assets'),
    ]) {
      expect(card(left).left, history.left);
      expect(card(right).right, history.right);
      expect(card(left).top, card(right).top);
      expect(card(left).right, lessThan(card(right).left));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('More adds a currency that can fund an offline transfer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = (await tester.runAsync(() => createCashWallet(db)))!;

    router.go('/more');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> digits(List<String> digits) async {
      final keypad = find.byType(NumberPad);
      for (final digit in digits) {
        await tap(find.descendant(of: keypad, matching: find.text(digit)));
      }
      await tap(find.byTooltip('Hide keypad'));
    }

    expect(find.byIcon(PhosphorIconsFill.circlesFour), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);
    expect(find.text('App settings'), findsOneWidget);
    for (final label in [
      'Preferences',
      'Currency',
      'Recurring',
      'Backup & restore',
    ]) {
      expect(find.text(label), findsNothing);
    }

    Future<void> checkPage(String tool, String? addTooltip) async {
      await tap(find.text(tool));
      final header = find.widgetWithText(AppBar, tool);
      expect(header, findsOneWidget);
      final appBar = tester.widget<AppBar>(header);
      final theme = Theme.of(tester.element(header));
      expect(appBar.centerTitle, isTrue);
      expect(appBar.titleTextStyle, theme.textTheme.titleMedium);
      final title = find.descendant(of: header, matching: find.text(tool));
      final style = DefaultTextStyle.of(tester.element(title)).style;
      expect(style.color, theme.colorScheme.onSurface);
      expect(style.fontSize, theme.textTheme.titleMedium?.fontSize);
      expect(style.fontWeight, theme.textTheme.titleMedium?.fontWeight);
      final addButton = find.descendant(
        of: header,
        matching: find.widgetWithIcon(IconButton, PhosphorIconsRegular.plus),
      );
      expect(addButton, addTooltip == null ? findsNothing : findsOneWidget);
      if (addTooltip != null) {
        expect(tester.widget<IconButton>(addButton).tooltip, addTooltip);
      }
      if (tool == 'Categories') {
        await tap(find.textContaining(RegExp(r'^Income \(\d+\)$')));
        await tester.enterText(find.byType(TextField), 'Side work');
        await tester.pumpAndSettle();
        await tap(addButton);
        expect(find.text('Add Income Category'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'Side work',
        );
        await tap(find.byType(CloseButton));
      }
      if (tool == 'Budgets') {
        await tap(addButton);
        expect(find.text('Set new budget'), findsOneWidget);
        await tap(find.byType(CloseButton));
      }
      await tap(
        find.byWidgetPredicate(
          (widget) => widget is BackButton || widget is CloseButton,
        ),
      );
    }

    for (final (tool, addTooltip) in [
      ('Loans', 'Add loan'),
      ('Categories', 'Add category'),
      ('Budgets', 'New budget'),
      ('History', null),
      ('Assets', 'Add purchase'),
    ]) {
      await checkPage(tool, addTooltip);
    }

    await tap(find.text('App settings'));
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    final preferences = find.ancestor(
      of: find.text('Currency'),
      matching: find.byType(Reveal),
    );
    expect(preferences, findsOneWidget);
    expect(
      find.descendant(of: preferences, matching: find.text('Language')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: preferences, matching: find.byType(Reveal)),
      findsNothing,
    );
    await checkPage('Backup & restore', null);
    await checkPage('Transfer data', null);
    Finder caret(String title) => find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.byIcon(PhosphorIconsRegular.caretRight),
    );
    for (final (title, value) in [
      ('Currency', 'IDR (Rp)'),
      ('Recurring', '0 scheduled'),
    ]) {
      expect(tester.getSize(caret(title)).width, AppDimensions.space16);
      expect(
        tester.getTopLeft(caret(title)).dx -
            tester.getTopRight(find.text(value)).dx,
        closeTo(AppDimensions.space4, 0.1),
      );
      expect(
        tester.getTopRight(caret(title)).dx,
        tester.getTopRight(caret('Language')).dx,
      );
    }
    await checkPage('Currency', 'Add currency');
    await checkPage('Recurring', null);
    await tap(find.text('Currency'));
    await tap(find.byTooltip('Add currency'));
    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), 'lcl');
    await tester.enterText(inputs.at(1), 'Local currency');
    await tester.enterText(inputs.at(2), 'L');
    await tester.pumpAndSettle();
    await tap(find.text('000'));
    await tap(find.text('Save currency'));
    final shortcut = find.byKey(const ValueKey('shortcut-LCL'));
    expect(
      find.descendant(of: shortcut, matching: find.text('000')),
      findsOneWidget,
    );
    for (final next in ['0', '00', '000', '0', '00']) {
      await tap(shortcut);
      expect(
        find.descendant(of: shortcut, matching: find.text(next)),
        findsOneWidget,
      );
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(Dialog), findsNothing);
    }
    await tap(find.byType(CloseButton));

    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    await tap(find.byType(CloseButton));
    expect(find.text('App settings'), findsOneWidget);
    final fab = find.byIcon(PhosphorIconsBold.plus);
    router.go('/wallet');
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Add wallet'));
    expect(
      find.textContaining('Exchange rate', findRichText: true),
      findsNothing,
    );
    await tap(find.text('Currency *'));
    await tap(find.text('LCL (L)'));
    final name = find.descendant(
      of: find.byKey(const ValueKey('wallet-name')),
      matching: find.byType(TextField),
    );
    await tester.enterText(name, 'Local wallet');
    await tester.pumpAndSettle();
    final saveWallet = find.widgetWithText(FilledButton, 'Save Wallet');
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    final walletRate = find.descendant(
      of: find.byKey(const ValueKey('rate-LCL')),
      matching: find.byType(TextField),
    );
    await tap(walletRate);
    await digits(['0']);
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    await tap(walletRate);
    await digits(['1', '0', '0', ',', '4']);
    await tap(find.text('Add initial balance'));
    await digits(['2', '0', ',', '2', '5']);
    await tap(find.text('Save Wallet'));
    final wallet = (await tester.runAsync(
      () => (db.select(
        db.wallets,
      )..where((row) => row.name.equals('Local wallet'))).getSingle(),
    ))!;
    expect(wallet.currency, 'LCL');
    expect(wallet.initialBalanceMinor, 2025);
    final quote = (await tester.runAsync(
      () => db.select(db.exchangeRates).getSingle(),
    ))!;
    expect(
      (quote.source, quote.destination, quote.rate),
      ('LCL', 'IDR', '100.4'),
    );

    router.go('/more');
    await tester.pumpAndSettle();
    await tap(fab);
    await tap(find.text('Transfer'));
    await tap(find.byKey(const ValueKey('from-wallet')));
    await tap(find.text('Local wallet'));
    await tap(find.text('To *'));
    await tap(find.text(cash.name));
    await tap(find.byType(NumberInputBox));
    expect(
      find.descendant(of: find.byType(NumberPad), matching: find.text('00')),
      findsOneWidget,
    );
    await digits(['1', ',', '2', '5']);

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final rate = find.descendant(
      of: find.byKey(const ValueKey('exchange-rate')),
      matching: find.byType(TextField),
    );
    expect(find.text('Saved · 100.40'), findsOneWidget);
    await tap(find.byTooltip('Open exchange rate keypad'));
    expect(tester.widget<TextField>(rate).keyboardType, TextInputType.none);
    expect(find.byType(NumberPad), findsOneWidget);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    expect(
      find.descendant(of: find.byType(NumberPad), matching: find.text('000')),
      findsOneWidget,
    );
    await digits(['1', '0', '0', '.', '4']);
    expect(tester.widget<TextField>(rate).controller!.text, '100.4');
    expect(find.text('${cash.name} receives'), findsOneWidget);
    expect(find.text('≈ Rp126'), findsOneWidget);
    await tap(rate);
    await tap(find.byType(NumberInputBox));
    expect(find.byType(NumberPad), findsOneWidget);
    expect(
      tester.widget<NumberPad>(find.byType(NumberPad)).controller,
      tester.widget<NumberInputBox>(find.byType(NumberInputBox)).controller,
    );
    await tap(find.byTooltip('Hide keypad'));
    await tap(find.byTooltip('Add transfer fee'));
    final fee = find.descendant(
      of: find.byKey(const ValueKey('fee')),
      matching: find.byType(TextField),
    );
    await tap(fee);
    expect(tester.widget<TextField>(fee).keyboardType, TextInputType.none);
    expect(tester.widget<NumberPad>(find.byType(NumberPad)).zeroShortcut, '00');
    await digits(['0', ',', '2', '5']);
    expect(tester.widget<TextField>(fee).controller!.text, '0,25');
    await tap(save);

    final transfer = (await tester.runAsync(
      () => db.select(db.transactions).getSingle(),
    ))!;
    expect(transfer.walletId, wallet.id);
    expect(transfer.toWalletId, cash.id);
    expect(transfer.amountMinor, 125);
    expect(transfer.toAmountMinor, 126);
    expect(transfer.feeMinor, 25);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Recurring displays posted and total counts for a bounded schedule',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        final wallet = await createCashWallet(db);
        await db.transactionsDao.createRule(
          type: TxType.expense,
          walletId: wallet.id,
          amountMinor: 2000,
          startDate: DateTime(2090, 1, 31),
          endDate: DateTime(2090, 12, 31),
          frequency: RecurFreq.monthly,
          firstAlreadyPosted: true,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.dark, home: const MorePage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('App settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Recurring'));
      await tester.pumpAndSettle();
      expect(find.text('1 scheduled'), findsOneWidget);
      await tester.tap(find.text('Recurring'));
      await tester.pumpAndSettle();
      expect(find.text('1/12 posted · 8%'), findsOneWidget);
      final progress = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(progress.value, closeTo(1 / 12, 0.001));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('rate pad accepts long fractions and resets on a currency swap', () {
    final form = TransactionFormData()
      ..setType(TxType.transfer)
      ..setWallet(1, WalletType.cash, 'IDR')
      ..setTransferTo(2, WalletType.cash, 'USD');
    addTearDown(form.dispose);
    final pad = form.exchangeRatePad;
    pad.open();
    for (final digit in '.0000666667.'.split('')) {
      pad.tapDigit(digit);
    }
    expect(form.exchangeRate.text, '0.0000666667');
    pad.tapBackspace();
    expect(pad.displayText, '0.000066666');
    for (var i = 0; i < 32; i++) {
      pad.tapDigit('1');
    }
    expect(form.exchangeRate.text.length, 32);
    form.swapTransfer();
    expect(pad.isOpen, isFalse);
    expect(pad.displayText, isEmpty);
  });

  test('recurring transfers post at the saved offline rate', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = (await createCashWallet(db)).id;
    await db.walletsDao.reconcileBalance(cash, 45000);
    final usd = await db.walletsDao.addWallet(
      name: 'Dollars',
      type: WalletType.cash,
      currency: 'USD',
    );
    final units = {
      for (final unit in await db.select(db.currencies).get()) unit.code: unit,
    };
    final form = TransactionFormData(currencyFor: (code) => units[code]);
    addTearDown(form.dispose);
    form
      ..setType(TxType.transfer)
      ..setWallet(cash, WalletType.cash, 'IDR')
      ..setTransferTo(usd, WalletType.cash, 'USD')
      ..amount.value = 15000;
    form.exchangeRate.text = '0.0000666667';
    form.dateField.value = DateTime(2024, 1, 31);
    form.repeatEnd.value = DateTime(2024, 3, 31);
    form.setRepeat(true);
    final first = await form.save(db.transactionsDao, db.plansDao);
    final tx = await db.transactionsDao.getEntry(first);
    expect(tx?.recurringRuleId, isNotNull);
    expect(tx?.toAmountMinor, 100);
    final results = await Future.wait([
      db.transactionsDao.postDueRecurring(),
      db.transactionsDao.postDueRecurring(),
    ]);
    expect(results.reduce((a, b) => a + b), 2);
    final transfers = await db.select(db.transactions).get();
    expect(transfers.map((entry) => entry.toAmountMinor), [100, 100, 100]);
  });
}
