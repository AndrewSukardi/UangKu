import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/chart/chart_page.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/home/home_page.dart';
import 'package:UangKu/features/page/budget.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/features/settings/currency_page.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/transfer_rate_field.dart';

class _TestPreferences extends AppPreferences {
  @override
  Future<void> set(String key, String value) async {
    state = {...state, key: value};
  }
}

void main() {
  setUp(() => initializeDateFormatting('en'));
  test('budgets and offline rates persist after reopening', () async {
    final dir = await Directory.systemTemp.createTemp('uangku_fx_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/wallet.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final int id;
    try {
      id = await db.budgetsDao.addBudget(
        name: 'Original',
        currency: 'IDR',
        amountMinor: 10000,
        period: BudgetPeriod.monthly,
      );
      await db.saveRate('USD', 'IDR', '16500');
    } finally {
      await db.close();
    }
    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final existing = await reopened.budgetsDao.watchProgressFor(id).first;
    expect(existing!.isCombined, isFalse);
    expect(existing.budgetMinor, 10000);
    expect((await reopened.loadRates()).rate('USD', 'IDR')!.display, '16500');
  });

  test(
    'combined scopes use transaction rates, report missing rates and isolate wallets',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cash = await createCashWallet(db);
      final usd = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      final other = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.cash,
        currency: 'USD',
      );
      final cat = await db.categoriesDao.addCategory(
        name: 'Sample',
        type: CategoryType.expense,
      );
      final child = await db.categoriesDao.addCategory(
        name: 'Small',
        type: CategoryType.expense,
        parentId: cat,
      );
      final id = await db.budgetsDao.addBudget(
        name: 'Shared',
        currency: 'IDR',
        amountMinor: 40000,
        period: BudgetPeriod.monthly,
        categoryId: cat,
        isCombined: true,
        walletIds: {cash.id, usd},
      );
      final start = DateTime(2025, 1);
      for (final (wallet, n, day) in [
        (cash.id, 1000, 1),
        (usd, 100, 2),
        (usd, 100, 9),
        (other, 999, 9),
      ]) {
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          categoryId: child,
          walletId: wallet,
          amountMinor: n,
          occurredAt: DateTime(2025, 1, day),
        );
      }
      Future<BudgetProgress> progress() async =>
          (await db.budgetsDao
                  .watchRangeProgress(
                    from: start,
                    toExclusive: DateTime(2025, 2),
                    period: BudgetPeriod.monthly,
                  )
                  .first)
              .single;
      expect((await progress()).missingRates, {'USD'});
      await db.saveRate(
        'USD',
        'IDR',
        '15000',
        effectiveAt: DateTime(2025, 1, 4),
      );
      await db.saveRate(
        'USD',
        'IDR',
        '16500,5',
        effectiveAt: DateTime(2025, 1, 8),
      );
      await db.saveRate(
        'USD',
        'IDR',
        '18000',
        effectiveAt: DateTime(2025, 2, 5),
      );
      final item = await progress();
      expect(item.budgetId, id);
      expect(item.spentMinor, 32501);
      expect(item.remainingMinor, 7499);
      expect(item.missingRates, isEmpty);
      expect(item.status, 'warning');
      final rates = await db.loadRates();
      expect(rates.balance(BigInt.from(100), 'USD', 'IDR'), BigInt.from(18000));
      expect(
        rates.balance(BigInt.from(-18000), 'IDR', 'USD'),
        BigInt.from(-100),
      );
      expect(rates.convert(100, 'USD', 'IDR', '2025-01-02'), 15000);
      expect(rates.convert(1, 'USD', 'IDR', '2025-01-09'), 165);
      expect(rates.convert(1, 'USD', 'IDR', '2025-01-01'), 150);
      expect(rates.convert(1, 'SGD', 'IDR', '2025-01-01'), isNull);
      final warnings = await db.budgetsDao.expenseOverruns(
        walletId: usd,
        categoryId: child,
        charges: [(date: DateTime(2025, 1, 10), amountMinor: 50)],
      );
      expect(warnings.single.projectedMinor, 40751);
      expect(
        await db.budgetsDao.expenseOverruns(
          walletId: other,
          categoryId: child,
          charges: [(date: DateTime(2025, 1, 10), amountMinor: 500)],
        ),
        isEmpty,
      );
      await expectLater(db.saveRate('USD', 'IDR', '0'), throwsArgumentError);
    },
  );

  testWidgets(
    'saved transfer quote flips, clears and previews the exact rate',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final book = (await tester.runAsync(() async {
        await db.saveRate('JPY', 'IDR', '113.80');
        return db.loadRates();
      }))!;
      final form =
          TransactionFormData(currencyFor: (code) => book.currencies[code])
            ..setType(TxType.transfer)
            ..setWallet(1, WalletType.cash, 'IDR')
            ..setTransferTo(2, WalletType.cash, 'JPY')
            ..amount.value = 100000;
      addTearDown(form.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: 288,
              child: ListenableBuilder(
                listenable: form,
                builder: (_, _) => TransferRateField(
                  form: form,
                  destination: book.currencies['JPY']!,
                  walletName: 'Cash 2',
                  saved: book.rate('IDR', 'JPY'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final flip = find.byTooltip('Flip exchange rate');
      expect(find.text('1 IDR ='), findsOneWidget);
      await tap(find.text('Saved · 0.00879'));
      expect(form.exchangeRate.text, '0.00879');
      expect(find.text('Cash 2 receives'), findsOneWidget);
      expect(find.text('≈ ¥879'), findsOneWidget);
      expect(find.text('Update saved rate'), findsNothing);
      form.amount.value = 1000000;
      await tester.pump();
      expect(find.text('≈ ¥8.787'), findsOneWidget);
      await tap(flip);
      expect(find.text('1 JPY ='), findsOneWidget);
      expect(find.text('Saved · 113.80'), findsOneWidget);
      expect(form.exchangeRate.text, '113.80');
      expect(find.text('≈ ¥8.787'), findsOneWidget);
      await tap(find.byTooltip('Open exchange rate keypad'));
      expect(form.exchangeRatePad.isOpen, isTrue);
      expect(form.exchangeRate.text, '113.80');
      form.exchangeRatePad.clear();
      await tester.pumpAndSettle();
      expect(find.text('Exchange rate is required'), findsOneWidget);
      expect(find.text('Cash 2 receives'), findsNothing);
      expect(form.isFormValid, isFalse);
      await tap(find.text('Saved · 113.80'));
      expect(find.text('Exchange rate is required'), findsNothing);
      expect(form.isFormValid, isTrue);
      await tap(flip);
      expect(form.exchangeRate.text, '0.00879');
      form.exchangeRatePad.tapBackspace();
      await tester.pumpAndSettle();
      expect(find.text('≈ ¥8.700'), findsOneWidget);
      expect(find.text('Update saved rate'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'a reverse entry saves in its original direction after a flip',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cash = await createCashWallet(db);
      final yen = await db.walletsDao.addWallet(
        name: 'Cash 2',
        type: WalletType.cash,
        currency: 'JPY',
      );
      final units = (await db.loadRates()).currencies;
      final form = TransactionFormData(currencyFor: (code) => units[code])
        ..setType(TxType.transfer)
        ..setWallet(cash.id, WalletType.cash, 'IDR')
        ..setTransferTo(yen, WalletType.cash, 'JPY')
        ..amount.value = 1000000
        ..flipRate();
      addTearDown(form.dispose);
      for (final digit in '113.80'.split('')) {
        form.exchangeRatePad.tapDigit(digit);
      }
      expect(form.convertedAmount, 8787);
      form.flipRate();
      expect(form.exchangeRate.text, '0.00879');
      form.flipRate();
      expect(form.exchangeRate.text, '113.80');
      form.flipRate();
      form.rememberRate = true;
      await form.save(db.transactionsDao, db.plansDao);
      final stored = await db.select(db.exchangeRates).getSingle();
      expect(
        (stored.source, stored.destination, stored.rate),
        ('JPY', 'IDR', '113.80'),
      );
      expect(
        (await db.select(db.transactions).getSingle()).toAmountMinor,
        8787,
      );
      form.flipRate();
      form.swapTransfer();
      expect(form.rateReversed, isFalse);
      expect(form.exchangeRate.text, isEmpty);
    },
  );

  testWidgets('changing base currency reuses the inverse for new wallets', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      await createCashWallet(db);
      await db.saveRate(
        'JPY',
        'IDR',
        '113.80',
        effectiveAt: DateTime(2026, 12, 25),
      );
      await db.saveRate(
        'USD',
        'IDR',
        '15850',
        effectiveAt: DateTime(2026, 12, 24),
      );
      await db.saveRate(
        'SGD',
        'IDR',
        '11750',
        effectiveAt: DateTime(2026, 12, 20),
      );
    });
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesProvider.overrideWith(_TestPreferences.new),
        ],
        child: MaterialApp(
          navigatorKey: nav,
          theme: AppTheme.light,
          home: const CurrencyPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String value) async {
      final item = find.text(value).last;
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    expect(find.text('Other currencies'), findsOneWidget);
    final baseKey = find.byKey(const ValueKey('shortcut-IDR'));
    await tester.tap(baseKey);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: baseKey, matching: find.text('0')),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    await tap('1 JPY = Rp 113,80');
    expect(find.byType(RateEditor), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.getCenter(find.byType(Dialog).first).dy, closeTo(300, 1));
    expect(find.text('Saved rate · 1 JPY = 113,80 IDR'), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.widget<NumberPad>(find.byType(NumberPad)).zeroShortcut, '0');
    final zeros = find.descendant(
      of: find.byType(NumberPad),
      matching: find.text('0'),
    );
    expect(zeros, findsNWidgets(2));
    await tester.tap(
      find.descendant(of: find.byType(NumberPad), matching: find.text('5')),
    );
    await tester.pumpAndSettle();
    await tester.tap(zeros.first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '50',
    );
    await tap('Cancel');
    expect(find.text('1 JPY = Rp 113,80'), findsOneWidget);
    expect(find.text('1 USD = Rp 15.850'), findsOneWidget);
    expect(find.text('1 SGD = Rp 11.750'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tap('Change');
    await tap('JPY (¥)');
    expect(find.text('1 IDR = ¥ 0,00879'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Other saved pairs'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Other saved pairs'), findsOneWidget);
    nav.currentState!.push(
      MaterialPageRoute<int>(builder: (_) => const WalletPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('JPY'), findsOneWidget);
    await tap('Currency *');
    await tap('IDR (Rp)');
    expect(find.text('Saved · 0,00879 JPY'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('wallet-name')),
        matching: find.byType(TextField),
      ),
      'Other cash',
    );
    await tester.pumpAndSettle();
    await tap('Save Wallet');
    final counts = await tester.runAsync(
      () async => (
        (await db.select(db.wallets).get()).length,
        (await db.select(db.exchangeRates).get()).length,
      ),
    );
    expect(counts, (2, 3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('only opted-in transfers save their rate, excluding fees', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = await createCashWallet(db);
    final usd = await db.walletsDao.addWallet(
      name: 'US',
      type: WalletType.cash,
      currency: 'USD',
    );
    final units = (await db.loadRates()).currencies;
    final form = TransactionFormData(currencyFor: (code) => units[code]);
    addTearDown(form.dispose);
    form.setType(TxType.transfer);
    form.setWallet(usd, WalletType.cash, 'USD');
    form.setTransferTo(cash.id, WalletType.cash, 'IDR');
    form.amount.value = 1000;
    form.exchangeRate.text = '16000';
    form.setUseFee(true);
    form.fee.value = 25;
    await form.save(db.transactionsDao, db.plansDao);
    expect((await db.loadRates()).rate('USD', 'IDR'), isNull);
    form.rememberRate = true;
    await form.save(db.transactionsDao, db.plansDao);
    expect((await db.loadRates()).rate('USD', 'IDR')!.display, '16000');
    form.swapTransfer();
    expect(form.rememberRate, isFalse);
  });

  testWidgets(
    'offline rates, combined home, analytics, budgets and confirmation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 860);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final (dollar, cat) = (await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final id = await db.walletsDao.addWallet(
          name: 'Dollars',
          type: WalletType.cash,
          currency: 'USD',
          initialBalanceMinor: 10000,
        );
        final category = await (db.select(
          db.categories,
        )..where((c) => c.name.equals('Housing'))).getSingle();
        for (final (wallet, kind, amount) in [
          (cash.id, TxType.income, 3000000),
          (cash.id, TxType.expense, 500000),
          (id, TxType.expense, 1000),
        ]) {
          await db.transactionsDao.addEntry(
            type: kind,
            categoryId: kind == TxType.expense ? category.id : null,
            walletId: wallet,
            amountMinor: amount,
            occurredAt: DateTime.now(),
          );
        }
        return ((await db.walletsDao.getWallet(id))!, category);
      }))!;
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            navigatorKey: nav,
            theme: AppTheme.light,
            home: const SizedBox(),
          ),
        ),
      );
      Future<void> show(Widget page) async {
        nav.currentState!.popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        final button = find.text(text).last;
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      try {
        await show(const HomePage());
        expect(find.text('Set rates for USD'), findsOneWidget);
        await show(const CurrencyPage());
        expect(find.text('Base currency'), findsOneWidget);
        expect(find.text('IDR (Rp)'), findsOneWidget);
        expect(find.text('Combine currencies'), findsNothing);
        final usd = find.byKey(const ValueKey('currency-USD'));
        expect(
          find.descendant(of: usd, matching: find.text('No saved rate')),
          findsOneWidget,
        );
        await tester.ensureVisible(usd);
        await tester.pumpAndSettle();
        await tester.tap(usd);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(
          find.textContaining('1 USD in IDR', findRichText: true),
          findsOneWidget,
        );
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        for (final digit in '16000'.split('')) {
          await tester.tap(
            find.descendant(
              of: find.byType(NumberPad),
              matching: find.text(digit),
            ),
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Hide keypad'));
        await tester.pumpAndSettle();
        await tap('Save rate');
        expect(find.text('1 USD = Rp 16.000'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        await show(const HomePage());
        expect(find.text('≈ Rp 3.940.000'), findsOneWidget);
        await tap('2 currencies');
        expect(find.text('Rp 2.500.000'), findsOneWidget);
        await show(BudgetPage(category: CategoryWithIcon(cat, null)));
        expect(find.text('Combined'), findsOneWidget);
        expect(find.text('All wallets'), findsOneWidget);
        final pad = tester
            .widget<NumberInputBox>(find.byType(NumberInputBox))
            .controller;
        pad.tapDigit('700000');
        await tester.pumpAndSettle();
        await tap('Save budget');
        final saved = await tester.runAsync(
          () => db.select(db.budgets).getSingle(),
        );
        expect(saved!.isCombined, isTrue);
        await show(const AnalyticsPage());
        expect(find.text('Combined'), findsOneWidget);
        expect(find.text('Spending by currency'), findsOneWidget);
        expect(find.text('Rp 660.000 / Rp 700.000'), findsOneWidget);
        expect(find.text('Rp 660.000 (100%)'), findsOneWidget);
        await tester.tap(find.byTooltip('Filter analytics'));
        await tester.pumpAndSettle();
        await tap('Dollars');
        await tap('Show 1 transaction');
        expect(find.text('Rp 160.000 / Rp 700.000'), findsOneWidget);
        expect(find.text('Rp 160.000 (100%)'), findsOneWidget);
        await tester.tap(find.text('USD').first);
        await tester.pumpAndSettle();
        expect(find.text('Spending by currency'), findsNothing);
        await show(
          TransactionPage(initial: (type: TxType.expense, wallet: dollar)),
        );
        final form = tester
            .widget<TransactionDateField>(find.byType(TransactionDateField))
            .formData;
        form.setCategory(cat.id);
        form.amount.value = 300;
        await tester.pumpAndSettle();
        await tap('Save');
        expect(find.text('Used Rp 660.000 of Rp 700.000'), findsOneWidget);
        expect(find.text('After saving Rp 708.000'), findsOneWidget);
        await tap('Cancel');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );
}
