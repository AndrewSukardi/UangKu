import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/chart/analytics_period.dart';
import 'package:UangKu/features/chart/analytics_picker.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/chart/chart_page.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_calendar.dart';
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/currency_filter.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/history_day_card.dart';
import 'package:UangKu/widgets/history_transaction_row.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/reveal.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets('Analytics combines category branches, wallets and currency', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = (await createCashWallet(db)).id;
      final bank = await db.walletsDao.addWallet(
        name: 'Bank',
        type: WalletType.bank,
        currency: 'IDR',
      );
      final usd = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      final categories = await db.select(db.categories).get();
      int id(String name) => categories.firstWhere((c) => c.name == name).id;
      for (final (wallet, category, amount) in [
        (cash, 'Food & Drink', 3000),
        (cash, 'Coffee', 1000),
        (cash, 'Transport', 6000),
        (bank, 'Coffee', 2000),
        (usd, 'Coffee', 200),
      ]) {
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: wallet,
          categoryId: id(category),
          amountMinor: amount,
          occurredAt: DateTime.now(),
        );
      }
      for (final name in ['Food & Drink', 'Transport']) {
        await db.budgetsDao.addBudget(
          name: '$name limit',
          categoryId: id(name),
          currency: 'IDR',
          amountMinor: 20000,
          period: BudgetPeriod.monthly,
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const AnalyticsPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder pill(String name) => find.widgetWithText(FilterPill, name);
    final filter = find.byTooltip('Filter analytics');
    await tap(filter);
    expect(
      tester.getTopLeft(find.text('Category')).dy,
      greaterThan(tester.getTopLeft(find.text('Wallet')).dy),
    );
    await tap(pill('Food & Drink'));
    expect(find.text('Show 3 transactions'), findsOneWidget);
    await tap(pill('Cash'));
    expect(find.text('3 active'), findsOneWidget);
    await tap(find.text('Show 2 transactions'));
    expect(find.text('- Rp 4.000'), findsOneWidget);
    expect(find.text('Rp 4.000 / Rp 20.000'), findsOneWidget);
    expect(find.text('Transport limit'), findsNothing);
    await tap(filter);
    await tap(pill('Transport'));
    expect(find.text('Show 3 transactions'), findsOneWidget);
    await tap(pill('Transport'));
    await tap(pill('Choose categories'));
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(PickerChoiceRow, 'Coffee'));
    await tap(find.text('Apply'));
    expect(tester.widget<FilterPill>(pill('Food & Drink')).selected, isFalse);
    expect(tester.widget<FilterPill>(pill('Coffee')).selected, isTrue);
    await tap(find.text('Show 1 transaction'));
    expect(find.text('- Rp 1.000'), findsOneWidget);
    expect(find.text('Rp 1.000 (100%)'), findsOneWidget);
    expect(find.text('Rp 1.000 / Rp 20.000'), findsOneWidget);
    await tap(filter);
    await tap(find.text('Reset'));
    expect(find.text('- Rp 12.000'), findsOneWidget);
    expect(find.text(r'- $ 2,00'), findsOneWidget);
    await tester.runAsync(() => db.saveRate('USD', 'IDR', '16000'));
    await tester.pumpAndSettle();
    await tap(filter);
    await tap(pill('Food & Drink'));
    await tap(find.text('Show 4 transactions'));
    expect(find.text('Combined'), findsOneWidget);
    expect(find.text('- Rp 38.000'), findsOneWidget);
    expect(find.text('Rp 35.000 (92%)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Analytics hides currency when all wallets use the same code', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      await createCashWallet(db);
      await db.walletsDao.addWallet(
        name: 'Everyday bank',
        type: WalletType.bank,
        currency: 'IDR',
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const AnalyticsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filter analytics'));
    await tester.pumpAndSettle();
    expect(find.text('Currency'), findsNothing);
    expect(find.text('All currencies'), findsNothing);
    expect(find.widgetWithText(FilterPill, 'IDR'), findsNothing);
    expect(find.text('1 active'), findsNothing);
    await tester.tap(find.widgetWithText(FilterPill, 'Cash'));
    await tester.pumpAndSettle();
    expect(find.text('1 active'), findsOneWidget);
    await tester.tap(find.text('Show 0 transactions'));
    await tester.pumpAndSettle();
    expect(find.byIcon(PhosphorIconsFill.funnel), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Analytics filters the selected period by wallet and currency', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now();
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final bank = await db.walletsDao.addWallet(
        name: 'Everyday bank',
        type: WalletType.bank,
        currency: 'IDR',
      );
      final travel = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.cash,
        currency: 'USD',
      );
      final categories = await db.select(db.categories).get();
      final food = categories.firstWhere((c) => c.name == 'Food & Drink').id;
      final bus = categories.firstWhere((c) => c.name == 'Transport').id;
      for (final (id, amount, category, date) in [
        (cash.id, 3000, food, now),
        (bank, 8000, bus, now),
        (travel, 250, food, now),
        (cash.id, 1500, food, DateTime(now.year, now.month, 0)),
        (bank, 1000, bus, DateTime(now.year, now.month, 0)),
      ]) {
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: id,
          amountMinor: amount,
          occurredAt: date,
          categoryId: category,
        );
      }
      await db.transactionsDao.addTransfer(
        fromWalletId: cash.id,
        toWalletId: bank,
        amountMinor: 100,
        occurredAt: now,
      );
      await db.budgetsDao.addBudget(
        name: 'Daily costs',
        currency: 'IDR',
        amountMinor: 20000,
        period: BudgetPeriod.monthly,
      );
      await db.budgetsDao.addBudget(
        name: 'Bank only',
        currency: 'IDR',
        amountMinor: 30000,
        period: BudgetPeriod.monthly,
        walletIds: {bank},
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const AnalyticsPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final filter = find.byTooltip('Filter analytics');
    Finder pill(String label) => find.widgetWithText(FilterPill, label);
    expect(
      tester.getRect(filter).left,
      greaterThan(tester.getRect(find.byType(AnalyticsPicker)).right),
    );
    expect(find.text('- Rp 11.000'), findsOneWidget);
    await tap(filter);
    expect(find.text('Currency'), findsOneWidget);
    expect(pill('All currencies'), findsOneWidget);
    expect(find.text('Date range'), findsNothing);
    expect(find.text('Show 2 transactions'), findsOneWidget);
    await tap(pill('Cash'));
    expect(find.text('2 active'), findsOneWidget);
    await tap(find.text('Show 1 transaction'));
    expect(find.text('- Rp 3.000'), findsOneWidget);
    expect(find.text('100% more spent'), findsOneWidget);
    expect(find.text('Rp 3.000 (100%)'), findsOneWidget);
    expect(find.text('Rp 3.000 / Rp 20.000'), findsOneWidget);
    expect(find.text('Bank only'), findsNothing);
    await tap(filter);
    await tap(pill('Everyday bank'));
    expect(find.text('Show 2 transactions'), findsOneWidget);
    await tester.tapAt(const Offset(5, 8));
    await tester.pumpAndSettle();
    expect(find.text('- Rp 3.000'), findsOneWidget);
    await tap(find.text('Week'));
    expect(find.text('Rp 3.000 / Rp 20.000'), findsNothing);
    await tap(filter);
    expect(tester.widget<FilterPill>(pill('Cash')).selected, isTrue);
    await tap(pill('USD'));
    expect(tester.widget<FilterPill>(pill('All wallets')).selected, isTrue);
    await tap(find.text('Show 1 transaction'));
    expect(find.text(r'- $ 2,50'), findsOneWidget);
    expect(
      tester.widget<CurrencyFilter>(find.byType(CurrencyFilter)).selected,
      'USD',
    );
    await tap(find.text('Month'));
    await tap(filter);
    await tap(find.text('Reset'));
    expect(find.text('- Rp 11.000'), findsOneWidget);
    expect(find.text(r'- $ 2,50'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.funnel), findsOneWidget);
    await tap(find.text('Custom'));
    await tap(filter);
    expect(find.text('Apply filters'), findsOneWidget);
    await tap(pill('Cash'));
    await tap(find.text('Apply filters'));
    expect(find.text('Select date range'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('all-wallet history groups transfers and shows both currencies', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final dollars = await db.walletsDao.addWallet(
        name: 'Cash 2',
        type: WalletType.cash,
        currency: 'USD',
      );
      for (final minute in [19, 50]) {
        await db.transactionsDao.addTransfer(
          fromWalletId: cash.id,
          toWalletId: dollars,
          amountMinor: 500000,
          feeMinor: 9000,
          toAmountMinor: 3000,
          occurredAt: DateTime(2026, 12, 19, 1, minute),
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TransactionHistoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.ancestor(
      of: find.text('01:50'),
      matching: find.byType(RaisedSurface),
    );
    expect(
      find.ancestor(of: card, matching: find.byType(Reveal)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(Reveal)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('01:19')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsOneWidget,
    );
    expect(find.text('Cash to Cash 2'), findsNWidgets(2));
    expect(
      tester.widget<HistoryDayCard>(find.byType(HistoryDayCard)).label,
      isNotNull,
    );
    expect(find.text('Transfer'), findsNWidgets(2));
    expect(find.text('Rp 509.000'), findsNWidgets(2));
    expect(find.text(r'$ 30,00'), findsNWidgets(2));
    final firstRow = find.widgetWithText(HistoryTransactionRow, '01:50');
    Rect inRow(String text) => tester.getRect(
      find.descendant(of: firstRow, matching: find.text(text)),
    );
    final sent = inRow('Rp 509.000');
    final received = inRow(r'$ 30,00');
    final time = inRow('01:50');
    expect(sent.bottom, lessThanOrEqualTo(received.top + 0.1));
    expect(received.bottom, lessThanOrEqualTo(time.top + 0.1));
    expect(time.right, closeTo(sent.right, 0.1));
    expect(time.right, closeTo(received.right, 0.1));
    final label = find.text('Total transactions');
    final total = find.text('Rp 1.018.000');
    final count = find.text('2');
    expect(
      tester.getTopLeft(total).dy,
      greaterThan(tester.getBottomLeft(label).dy),
    );
    expect(
      tester.getTopLeft(total).dx,
      closeTo(tester.getTopLeft(label).dx, 0.5),
    );
    expect(
      tester.getCenter(count).dx,
      greaterThan(tester.getTopRight(total).dx),
    );
    expect(
      tester.getCenter(count).dy,
      closeTo(
        (tester.getTopLeft(label).dy + tester.getBottomLeft(total).dy) / 2,
        0.5,
      ),
    );
    expect(
      tester.getTopLeft(find.text('01:50')).dy,
      lessThan(tester.getTopLeft(find.text('01:19')).dy),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('History shows zero when empty and separate totals by currency', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final emptyWallet = (await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final usd = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      for (final (id, amount) in [(cash.id, 1234567890), (usd, 1234)]) {
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: id,
          amountMinor: amount,
          occurredAt: DateTime(2025, 8, 1),
        );
      }
      return db.walletsDao.addWallet(
        name: 'Unused',
        type: WalletType.bank,
        currency: 'IDR',
      );
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TransactionHistoryPage(initialWalletId: emptyWallet),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rp 0'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    await tester.tap(find.byTooltip('Filter transactions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('IDR 1.234.567.890'), findsOneWidget);
    expect(find.text('USD 12,34'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'History combines types, wallets and months and counts each transfer once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        final cash = (await createCashWallet(db)).id;
        final bank = await db.walletsDao.addWallet(
          name: 'Bank',
          type: WalletType.bank,
          currency: 'IDR',
        );
        final other = await db.walletsDao.addWallet(
          name: 'Savings',
          type: WalletType.savings,
          currency: 'IDR',
        );
        for (final (wallet, type, month, note) in [
          (cash, TxType.expense, 1, 'Groceries'),
          (bank, TxType.expense, 2, 'February bill'),
          (bank, TxType.income, 3, 'Salary'),
          (other, TxType.expense, 3, 'Other bill'),
        ]) {
          await db.transactionsDao.addEntry(
            type: type,
            walletId: wallet,
            amountMinor: 5000,
            occurredAt: DateTime(2025, month, 5, 17, 24),
            note: note,
          );
        }
        for (final (from, to, amount) in [
          (cash, bank, 2000),
          (bank, other, 3000),
          (other, cash, 4000),
        ]) {
          await db.transactionsDao.addTransfer(
            fromWalletId: from,
            toWalletId: to,
            amountMinor: amount,
            occurredAt: DateTime(2025, 3, 31, 23, 59),
          );
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TransactionHistoryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Filter transactions'));
      expect(find.text('Show 7 transactions'), findsOneWidget);
      for (final label in ['Expense', 'Transfer', 'Cash', 'Bank', 'Months']) {
        await tap(find.widgetWithText(FilterPill, label));
      }
      for (final month in ['January 2025', 'March 2025']) {
        await tap(find.widgetWithText(PickerChoiceRow, month));
      }
      await tap(find.text('Apply'));
      expect(find.text('3 active'), findsOneWidget);
      await tap(find.text('Show 4 transactions'));
      expect(find.byIcon(PhosphorIconsFill.funnel), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Rp 14.000'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('February bill'), findsNothing);
      expect(find.text('Salary'), findsNothing);
      expect(find.text('Other bill'), findsNothing);
      expect(find.text('Cash to Bank'), findsOneWidget);
      expect(find.text('Rp 2.000'), findsOneWidget);
      expect(find.text('- Rp 3.000'), findsOneWidget);
      expect(find.text('+ Rp 4.000'), findsOneWidget);
      await tap(find.text('+ Rp 4.000'));
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('+ Rp 4.000'),
        ),
        findsOneWidget,
      );
      await tap(find.text('Done'));
      await tap(find.byTooltip('Filter transactions'));
      for (final label in ['Expense', 'Transfer', 'Cash', 'Bank', '2 months']) {
        expect(
          tester
              .widget<FilterPill>(find.widgetWithText(FilterPill, label))
              .selected,
          isTrue,
        );
      }
      await tap(find.text('Reset'));
      expect(find.text('Total transactions'), findsOneWidget);
      expect(find.text('Rp 29.000'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Other bill'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Analytics shows period totals and calendar activity, with separate history',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime.now();
      DateTime day(int number) => DateTime(now.year, now.month, number);
      await tester.runAsync(() async {
        final cash = (await createCashWallet(db)).id;
        final bank = await db.walletsDao.addWallet(
          name: 'Everyday bank',
          type: WalletType.bank,
          currency: 'IDR',
        );
        final dollars = await db.walletsDao.addWallet(
          name: 'Dollar wallet',
          type: WalletType.cash,
          currency: 'USD',
        );
        final categories = await db.select(db.categories).get();
        final food = categories
            .singleWhere((item) => item.name == 'Food & Drink')
            .id;
        final transport = categories
            .singleWhere((item) => item.name == 'Transport')
            .id;
        await db.budgetsDao.addBudget(
          name: 'Living costs',
          currency: 'IDR',
          amountMinor: 20000,
          period: BudgetPeriod.monthly,
        );
        final dao = db.transactionsDao;
        for (final (name, type, wallet, amount, date, category) in [
          ('Bus ticket', TxType.expense, cash, 3000, day(2), transport),
          ('Freelance', TxType.income, bank, 10000, day(3), null),
          ('Bank pay', TxType.income, bank, 40000, day(4), null),
          ('Morning coffee', TxType.expense, cash, 5000, day(4), food),
          ('Dollar bonus', TxType.income, dollars, 2500, day(5), null),
          ('Previous trip', TxType.expense, cash, 1200, day(0), transport),
        ]) {
          await dao.addEntry(
            type: type,
            walletId: wallet,
            amountMinor: amount,
            occurredAt: date,
            categoryId: category,
            note: name,
          );
        }
        await dao.addTransfer(
          fromWalletId: cash,
          toWalletId: bank,
          amountMinor: 20000,
          feeMinor: 1000,
          occurredAt: day(7),
          note: 'Wallet top-up',
        );
        await dao.addTransfer(
          fromWalletId: cash,
          toWalletId: bank,
          amountMinor: 5000,
          occurredAt: day(now.day),
          note: 'Today’s transfer',
        );
        await dao.borrowMoney(
          counterparty: 'A',
          walletId: cash,
          currency: 'IDR',
          amountMinor: 9000,
          occurredAt: day(0),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: const AnalyticsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Analytics'), findsOneWidget);
      expect(find.text('History'), findsNothing);
      expect(find.text('Charts'), findsNothing);
      expect(find.text('+ Rp 42.000'), findsOneWidget);
      expect(find.text('Rp 50.000'), findsOneWidget);
      expect(find.text('Rp 8.000'), findsOneWidget);
      expect(find.text('567% more spent'), findsOneWidget);
      expect(find.text('Spending trend'), findsOneWidget);
      expect(find.text('Monthly budget'), findsOneWidget);
      expect(find.text('Rp 8.000 / Rp 20.000'), findsOneWidget);
      expect(find.text('Rp 12.000 left to spend'), findsOneWidget);
      expect(find.text('Top categories'), findsOneWidget);
      expect(find.text('Food & Drink'), findsOneWidget);
      expect(find.text('Rp 5.000 (63%)'), findsOneWidget);
      await tester.tap(find.byTooltip('Calendar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppCalendar>(find.byType(AppCalendar)).selectedDate,
        DateUtils.dateOnly(now),
      );
      final wheels = find.byType(ListWheelScrollView);
      FixedExtentScrollController wheel(Finder finder) =>
          tester.widget<ListWheelScrollView>(finder).controller!
              as FixedExtentScrollController;
      void expectSelectedMonth(DateTime month) {
        final picker = tester.widget<CalendarWheels>(
          find.byType(CalendarWheels),
        );
        expect(wheel(wheels.last).selectedItem + picker.firstYear, month.year);
        expect(wheel(wheels.first).selectedItem % 12, month.month - 1);
      }

      final monthFormat = DateFormat.yMMMM('en');
      final currentMonth = find.text(monthFormat.format(now));
      await tester.tap(currentMonth);
      await tester.pumpAndSettle();
      expectSelectedMonth(now);
      await tester.tap(currentMonth);
      await tester.pumpAndSettle();
      final day2 = find.byKey(ValueKey(day(2)));
      final day3 = find.byKey(ValueKey(day(3)));
      final day4 = find.byKey(ValueKey(day(4)));
      final emptyDay = find.byKey(ValueKey(day(now.day == 6 ? 8 : 6)));
      final transferDay = find.byKey(ValueKey(day(7)));
      final context = tester.element(day4);
      expect(find.byType(AppCalendar), findsOneWidget);
      void expectAlignedCalendarHeader() {
        Finder inCalendar(Finder finder) =>
            find.descendant(of: find.byType(AppCalendar), matching: finder);
        final weekend = inCalendar(find.text('S'));
        final dropdown = inCalendar(find.byIcon(PhosphorIconsBold.caretDown));
        final previous = inCalendar(find.byIcon(PhosphorIconsBold.caretLeft));
        final next = inCalendar(find.byIcon(PhosphorIconsBold.caretRight));
        final month = inCalendar(find.text(DateFormat.yMMMM('en').format(now)));
        for (final icon in [dropdown, previous, next]) {
          expect(
            tester.getSize(icon),
            const Size.square(AppDimensions.iconSize),
          );
          expect(
            tester.getCenter(icon).dy,
            closeTo(tester.getCenter(month).dy, 0.01),
          );
        }
        for (final (icon, day) in [
          (previous, weekend.first),
          (next, weekend.last),
        ]) {
          expect(
            tester.getCenter(icon).dx,
            closeTo(tester.getCenter(day).dx, 0.01),
          );
          final button = find.ancestor(
            of: icon,
            matching: find.byType(IconButton),
          );
          expect(
            tester.getSize(button),
            const Size.square(AppDimensions.touchTarget),
          );
        }
      }

      expectAlignedCalendarHeader();
      Color? dateColor(Finder cell) => DefaultTextStyle.of(
        tester.element(find.descendant(of: cell, matching: find.byType(Text))),
      ).style.color;
      Finder marker(Finder cell, Color color) => find.descendant(
        of: cell,
        matching: find.byWidgetPredicate(
          (widget) => widget is CalendarDot && widget.color == color,
        ),
      );
      Finder dayCircle(Finder cell) => find.descendant(
        of: cell,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      );
      void expectDotBelow(Finder cell, Color color) {
        final circle = tester.getRect(dayCircle(cell));
        final dot = tester.getRect(marker(cell, color));
        expect(dot.top - circle.bottom, closeTo(AppDimensions.space4, 0.01));
        expect(dot.center.dx, closeTo(circle.center.dx, 0.01));
      }

      Future<void> scrollCalendarToTop() async {
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
      }

      expect(marker(day2, context.extra.error.onContainer), findsOneWidget);
      expect(marker(day3, context.extra.blue.foreground), findsOneWidget);
      expect(marker(day4, context.extra.lavender.foreground), findsOneWidget);
      expect(dateColor(emptyDay), Colors.grey.shade600);
      expect(dateColor(now.day == 3 ? day2 : day3), context.colors.onSurface);
      expect(
        find.bySemanticsLabel(RegExp('.*, Income and expense')),
        findsOneWidget,
      );
      expect(find.text('Today’s transfer'), findsOneWidget);
      expect(find.text('Today'), findsNothing);
      expect(
        find.descendant(
          of: find.widgetWithText(HistoryTransactionRow, 'Today’s transfer'),
          matching: find.text('00:00'),
        ),
        findsOneWidget,
      );
      for (final arrow in [
        PhosphorIconsBold.arrowDownLeft,
        PhosphorIconsBold.arrowUpRight,
      ]) {
        expect(
          find.descendant(
            of: find.widgetWithText(HistoryTransactionRow, 'Today’s transfer'),
            matching: find.byIcon(arrow),
          ),
          findsOneWidget,
        );
      }
      expect(find.text(now.day == 4 ? 'Bus ticket' : 'Bank pay'), findsNothing);
      expect(find.text('All days'), findsNothing);

      await tester.tap(day4);
      await tester.pumpAndSettle();
      final selectedCircle = tester.widget<Container>(dayCircle(day4));
      expect(
        (selectedCircle.decoration! as BoxDecoration).color,
        context.colors.primary,
      );
      expectDotBelow(day4, context.extra.lavender.foreground);
      expectDotBelow(day3, context.extra.blue.foreground);
      expect(find.text('Today'), findsNothing);
      expect(find.text('Yesterday'), findsNothing);
      expect(
        find.text(DateFormat('EEE, d MMM y', 'en').format(day(4))),
        findsNothing,
      );
      expect(find.text('Morning coffee'), findsOneWidget);
      expect(
        find.widgetWithText(HistoryTransactionRow, 'Cash'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(HistoryTransactionRow, 'Everyday bank'),
        findsOneWidget,
      );
      final summary = find.byType(TransactionSummary);
      final card = find.byType(HistoryDayCard);
      expect(card, findsOneWidget);
      expect(tester.widget<HistoryDayCard>(card).label, isNull);
      expect(
        tester.getTopLeft(summary).dy,
        greaterThan(tester.getBottomLeft(find.byType(AppCalendar)).dy),
      );
      expect(
        tester.getBottomLeft(summary).dy,
        lessThanOrEqualTo(tester.getTopLeft(card).dy),
      );
      void expectDailyTotal(String amount, int count) {
        expect(
          find.descendant(
            of: summary,
            matching: find.text('Total transactions'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: summary, matching: find.text(amount)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: summary, matching: find.text('$count')),
          findsOneWidget,
        );
      }

      expectDailyTotal(
        now.day == 4 ? 'Rp 50.000' : 'Rp 45.000',
        now.day == 4 ? 3 : 2,
      );
      expect(
        find.descendant(of: card, matching: find.byType(HistoryTransactionRow)),
        findsNWidgets(now.day == 4 ? 3 : 2),
      );
      expect(find.text('Bus ticket'), findsNothing);
      expect(
        tester
            .widget<TextButton>(
              find.descendant(of: emptyDay, matching: find.byType(TextButton)),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(emptyDay, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Morning coffee'), findsOneWidget);
      expect(find.text('No transactions on this day.'), findsNothing);
      await tester.tap(transferDay);
      await tester.pumpAndSettle();
      expectDailyTotal(
        now.day == 7 ? 'Rp 26.000' : 'Rp 21.000',
        now.day == 7 ? 2 : 1,
      );
      expect(
        find.text('Cash to Everyday bank'),
        findsNWidgets(now.day == 7 ? 2 : 1),
      );
      expect(find.text('Wallet top-up'), findsOneWidget);
      expect(find.text('Morning coffee'), findsNothing);
      await tester.tap(day4);
      await tester.pumpAndSettle();
      expect(find.text('Morning coffee'), findsOneWidget);
      expect(find.text('Bus ticket'), findsNothing);
      await tester.tap(find.text('Morning coffee'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      expect(find.byTooltip('Add bookmark'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank pay'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add bookmark'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // More opens history as a separate route. Exercise its filters here.
      Navigator.of(tester.element(day4)).push(
        MaterialPageRoute<void>(builder: (_) => const TransactionHistoryPage()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total transactions'), findsOneWidget);
      final filters = find.byTooltip('Filter transactions');
      final header = find.widgetWithText(AppBar, 'History');
      expect(find.descendant(of: header, matching: filters), findsOneWidget);
      expect(
        tester.widget<AppBar>(header).backgroundColor,
        context.colors.primaryContainer,
      );
      expect(find.byIcon(PhosphorIconsRegular.funnel), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Previous trip'), 180);
      await tester.pumpAndSettle();
      expect(find.text('Previous trip'), findsOneWidget);
      await tester.ensureVisible(find.text('Borrowed from A'));
      await tester.tap(find.text('Borrowed from A'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      expect(find.text('Linked plan'), findsOneWidget);
      expect(find.byTooltip('Add bookmark'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 700));
      await tester.pumpAndSettle();
      await tester.tap(filters);
      await tester.pumpAndSettle();
      Future<void> choose(String label) async {
        final option = find.widgetWithText(FilterPill, label);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      await choose('Debt & IOU');
      expect(find.text('Show 1 transaction'), findsOneWidget);
      await choose('Income');
      expect(find.text('Show 4 transactions'), findsOneWidget);
      await choose('All types');
      await choose('Expense');
      await choose('Cash');
      await tester.tap(find.text('Show 3 transactions'));
      await tester.pumpAndSettle();
      expect(find.text('Cash · Expense'), findsOneWidget);
      expect(find.text('Morning coffee'), findsOneWidget);
      expect(find.text('Previous trip'), findsOneWidget);
      expect(find.text('Bank pay'), findsNothing);
      expect(find.text('Wallet top-up'), findsNothing);

      await tester.tap(filters);
      await tester.pumpAndSettle();
      await choose('Custom');
      expect(find.byType(AppCalendar), findsOneWidget);
      expect(find.text('Select start date'), findsOneWidget);
      expectAlignedCalendarHeader();
      // At 360 dp the weekday columns are narrower than the tap targets.
      tester.view.physicalSize = const Size(360, 900);
      await tester.pumpAndSettle();
      expectAlignedCalendarHeader();
      tester.view.physicalSize = const Size(390, 900);
      await tester.pumpAndSettle();
      final okay = find.widgetWithText(FilledButton, 'OK');
      expect(tester.widget<FilledButton>(okay).onPressed, isNull);
      await tester.tap(day2);
      await tester.pumpAndSettle();
      expect(find.text('Select end date'), findsOneWidget);
      expect(tester.widget<FilledButton>(okay).onPressed, isNull);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(day(0))));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      final inRange = tester.widget<Semantics>(find.byKey(ValueKey(day(1))));
      expect(inRange.properties.label, endsWith('In selected range'));
      expect(inRange.properties.selected, isTrue);
      await tester.tap(okay);
      await tester.pumpAndSettle();

      final dateFormat = DateFormat.yMMMd('en');
      final rangeLabel =
          '${dateFormat.format(day(0))} – ${dateFormat.format(day(2))}';
      await choose(rangeLabel);
      final restored = tester.widget<AppCalendar>(find.byType(AppCalendar));
      expect(restored.selectedRange, DateTimeRange(start: day(0), end: day(2)));
      await tester.tap(find.byKey(ValueKey(day(0))));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(okay).onPressed, isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text(rangeLabel), findsOneWidget);
      await tester.tap(find.text('Show 2 transactions'));
      await tester.pumpAndSettle();
      expect(find.text('Bus ticket'), findsOneWidget);
      expect(find.text('Previous trip'), findsOneWidget);
      expect(find.text('Morning coffee'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Next month'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('+ Rp 7.800'), findsOneWidget);
      expect(find.text('Monthly budget'), findsOneWidget);
      expect(find.text('Rp 1.200 / Rp 20.000'), findsOneWidget);
      expect(find.text('Rp 1.200 (100%)'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('+ Rp 42.000'), findsOneWidget);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly budget'), findsOneWidget);
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.text('Yearly budget'), findsOneWidget);
      expect(find.text('Jan'), findsOneWidget);
      expect(find.text('Dec'), findsOneWidget);
      expect(
        find.text(now.month == 1 ? '+ Rp 42.000' : '+ Rp 49.800'),
        findsOneWidget,
      );
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(CurrencyFilter, 'IDR'), findsOneWidget);
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      expect(find.text(r'+ $ 25,00'), findsOneWidget);
      expect(find.text(r'$ 25,00'), findsOneWidget);
      expect(find.text('No spending in this period.'), findsOneWidget);
      expect(find.text('Rp 8.000 / Rp 20.000'), findsNothing);
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      dispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(333, 760);
      await tester.pumpAndSettle();
      expect(
        Theme.of(
          tester.element(find.textContaining('Net cash flow')),
        ).brightness,
        Brightness.dark,
      );

      await tester.tap(find.byTooltip('Calendar'));
      await tester.pumpAndSettle();
      expect(dateColor(emptyDay), Colors.grey.shade500);
      expectDotBelow(day4, tester.element(day4).extra.lavender.foreground);
      await tester.scrollUntilVisible(find.text('Morning coffee'), 120);
      expect(find.text('Morning coffee'), findsOneWidget);
      await scrollCalendarToTop();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text(DateFormat.yMMMM('en').format(day(0))), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No transactions on this day.'),
        150,
      );
      expectDailyTotal('Rp 0', 0);
      expect(card, findsNothing);
      expect(find.text('Previous trip'), findsNothing);
      final previousDay = find.byKey(ValueKey(day(0)));
      await tester.ensureVisible(previousDay);
      await tester.tap(previousDay);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Previous trip'), 150);
      expect(find.text('Previous trip'), findsOneWidget);
      expect(find.text('Today'), findsNothing);

      await scrollCalendarToTop();
      final previousMonth = find.text(monthFormat.format(day(0)));
      await tester.tap(previousMonth);
      await tester.pumpAndSettle();
      expect(wheels, findsNWidgets(2));
      final monthWheel = wheel(wheels.first);
      expectSelectedMonth(day(0));
      final initialMonth = monthWheel.selectedItem;
      await tester.drag(wheels.first, const Offset(0, -60));
      await tester.pumpAndSettle();
      final chosenMonth = monthWheel.selectedItem;
      expect(chosenMonth, isNot(initialMonth));
      final chosenMonthLabel = find.text(
        monthFormat.format(DateTime(day(0).year, chosenMonth % 12 + 1)),
      );
      expect(chosenMonthLabel, findsOneWidget);
      await tester.tap(chosenMonthLabel);
      await tester.pumpAndSettle();
      expect(wheels, findsNothing);
      final selectedDay = tester
          .widget<AppCalendar>(find.byType(AppCalendar))
          .selectedDate!;
      await tester.tap(chosenMonthLabel);
      await tester.pumpAndSettle();
      expectSelectedMonth(selectedDay);
      await tester.tap(chosenMonthLabel);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppCalendar>(find.byType(AppCalendar)).selectedDate,
        selectedDay,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'All keeps charts, bar selections and budgets separate by currency',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 850);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final today = DateUtils.dateOnly(DateTime.now());
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final usd = await db.walletsDao.addWallet(
          name: 'US cash',
          type: WalletType.cash,
          currency: 'USD',
        );
        await db.walletsDao.addWallet(
          name: 'Singapore',
          type: WalletType.bank,
          currency: 'SGD',
        );
        for (final (code, wallet, amount, limit) in [
          ('IDR', cash.id, 12000, 10000),
          ('USD', usd, 325, 1000),
        ]) {
          await db.transactionsDao.addEntry(
            walletId: wallet,
            type: TxType.expense,
            amountMinor: amount,
            occurredAt: today,
          );
          await db.budgetsDao.addBudget(
            name: '$code groceries',
            currency: code,
            amountMinor: limit,
            period: BudgetPeriod.monthly,
          );
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.dark, home: const AnalyticsPage()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> choose(String label) => tap(
        find.descendant(
          of: find.byType(CurrencyFilter),
          matching: find.text(label),
        ),
      );
      expect(find.text('- Rp 12.000'), findsOneWidget);
      expect(find.text(r'- $ 3,25'), findsNothing);
      await choose('All');
      expect(find.byType(CurrencyHeading), findsNWidgets(3));
      for (final label in [
        'Net cash flow',
        'Spending trend',
        'Monthly budget',
        'Top categories',
      ]) {
        expect(find.text(label), findsNWidgets(3));
      }
      expect(find.text('- Rp 12.000'), findsOneWidget);
      expect(find.text(r'- $ 3,25'), findsOneWidget);
      expect(find.text('Rp 12.000 / Rp 10.000'), findsOneWidget);
      expect(find.text(r'$ 3,25 / $ 10,00'), findsOneWidget);
      expect(find.text('Rp 12.000 (100%)'), findsOneWidget);
      expect(find.text(r'$ 3,25 (100%)'), findsOneWidget);
      expect(find.text('No monthly budget in SGD.'), findsOneWidget);

      await tap(find.text('Week'));
      expect(find.text('Spending trend'), findsNWidgets(3));
      final day = find.text(
        '${DateFormat.E('en').format(today)}\n${today.day}',
      );
      await tap(day.first);
      expect(find.textContaining(' · Rp 12.000 spent'), findsOneWidget);
      expect(find.textContaining(r' · $ 3,25 spent'), findsNothing);
      await tap(find.text('Month'));
      await choose('USD');
      expect(find.text('Spending trend'), findsOneWidget);
      expect(find.text('- Rp 12.000'), findsNothing);
      expect(find.text(r'$ 3,25 / $ 10,00'), findsOneWidget);
      await choose('SGD');
      await tap(find.text('Budgets'));
      expect(find.text('No budgets in SGD yet'), findsOneWidget);
      await choose('All');
      expect(find.text('USD groceries'), findsOneWidget);
      expect(find.text('IDR groceries'), findsOneWidget);
      expect(find.text('Rp 2.000 over budget'), findsOneWidget);
      await choose('USD');
      expect(find.text('IDR groceries'), findsNothing);
      expect(find.text('USD groceries'), findsOneWidget);
      await tap(find.byTooltip('New budget'));
      expect(find.text('Spending limit (USD) *'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Analytics keeps overlapping limits separate and handles empty months',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final today = DateTime.now();
      await tester.runAsync(() async {
        final cash = (await createCashWallet(db)).id;
        final food = (await db.select(db.categories).get()).singleWhere(
          (item) => item.name == 'Food & Drink',
        );
        for (final (name, category, limit) in [
          ('Groceries', food.id, 3000),
          ('Household', null, 25000),
        ]) {
          await db.budgetsDao.addBudget(
            name: name,
            currency: 'IDR',
            amountMinor: limit,
            categoryId: category,
            period: BudgetPeriod.monthly,
          );
        }
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: cash,
          categoryId: food.id,
          amountMinor: 5000,
          occurredAt: today,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.dark, home: const AnalyticsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('- Rp 5.000'), findsOneWidget);
      expect(find.text('Monthly budgets'), findsOneWidget);
      expect(find.text('Rp 2.000 over budget'), findsOneWidget);
      expect(find.text('Rp 20.000 left to spend'), findsOneWidget);
      expect(find.text('Rp 5.000 (100%)'), findsOneWidget);
      expect(find.textContaining('% more spent'), findsNothing);

      await tester.tap(find.text(DateFormat.yMMMM('en').format(today)));
      await tester.pumpAndSettle();
      final wheels = find.byType(ListWheelScrollView);
      expect(wheels, findsNWidgets(2));
      FixedExtentScrollController controller(Finder wheel) =>
          tester.widget<ListWheelScrollView>(wheel).controller!
              as FixedExtentScrollController;
      final earlier = DateTime(today.year, today.month - 1, 1);
      controller(wheels.first).jumpToItem(earlier.month - 1);
      await tester.pumpAndSettle();
      controller(wheels.last).jumpToItem(earlier.year - 1900);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();
      expect(find.text(DateFormat.yMMMM('en').format(earlier)), findsOneWidget);
      expect(find.text('No spending this month.'), findsOneWidget);
      expect(find.text('Monthly budgets'), findsOneWidget);
      expect(find.text('Rp 0'), findsNWidgets(3));
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${today.year}'));
      await tester.pumpAndSettle();
      expect(wheels, findsOneWidget);
      controller(wheels).jumpToItem(today.year - 1901);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('${today.year - 1}'), findsOneWidget);
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.text(DateFormat.yMMMM('en').format(earlier)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Week selects a full row and Custom includes both dates', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now();
    DateTime day(int d, [int hour = 0]) =>
        DateTime(now.year, now.month, d, hour);
    await tester.runAsync(() async {
      final cash = (await createCashWallet(db)).id;
      await db.budgetsDao.addBudget(
        name: 'Spending limit',
        currency: 'IDR',
        amountMinor: 70000,
        period: BudgetPeriod.weekly,
      );
      for (final (date, amount, type) in [
        (day(1), 1000, TxType.expense),
        (day(2), 25000, TxType.income),
        (day(20, 23), 9500, TxType.expense),
        (day(21), 3000, TxType.expense),
      ]) {
        await db.transactionsDao.addEntry(
          type: type,
          walletId: cash,
          occurredAt: date,
          amountMinor: amount,
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const AnalyticsPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Week');
    await tap(calendarRangeLabel(calendarWeek(now)));
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Tap any day to select its week.'), findsOneWidget);
    final selected = calendarWeek(day(1));
    if (tester.widget<AppCalendar>(find.byType(AppCalendar)).month.month !=
        now.month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(ValueKey(day(1))));
    await tester.pumpAndSettle();
    for (var i = 0; i < 7; i++) {
      final date = DateUtils.addDaysToDate(selected.start, i);
      final cell = tester.widget<Semantics>(find.byKey(ValueKey(date)));
      expect(cell.properties.selected, isTrue);
    }
    await tap('OK');
    expect(find.text(calendarRangeLabel(selected)), findsOneWidget);
    await tap('Custom');
    final picker = find.byType(AnalyticsPicker);
    Finder pickerIcon(IconData icon) =>
        find.descendant(of: picker, matching: find.byIcon(icon));
    expect(pickerIcon(PhosphorIconsRegular.caretLeft), findsNothing);
    expect(pickerIcon(PhosphorIconsRegular.caretRight), findsNothing);
    expect(pickerIcon(PhosphorIconsRegular.calendarBlank), findsNothing);
    expect(
      tester.widget<Text>(find.text('Select date range')).textAlign,
      TextAlign.left,
    );
    expect(find.text('Change'), findsNothing);
    expect(find.textContaining('Net cash flow'), findsNothing);
    expect(find.text('Spending trend'), findsNothing);
    await tap('Select date range');
    expect(find.text('Select start date'), findsOneWidget);
    expect(
      tester.widget<AppCalendar>(find.byType(AppCalendar)).selectedRange,
      isNull,
    );
    await tap('Cancel');
    expect(find.text('Period budget'), findsNothing);
    expect(find.text('Top categories'), findsNothing);
    await tester.tap(pickerIcon(PhosphorIconsRegular.caretDown));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(day(2))));
    await tester.pumpAndSettle();
    expect(find.text('Select end date'), findsOneWidget);
    final monthLabel = DateFormat.yMMMM('en').format(now);
    await tap(monthLabel);
    expect(find.byType(CalendarWheels), findsOneWidget);
    final rotation = find.descendant(
      of: find.byType(AppCalendar),
      matching: find.byType(AnimatedRotation),
    );
    expect(tester.widget<AnimatedRotation>(rotation).turns, 0);
    await tap(monthLabel);
    expect(tester.widget<AnimatedRotation>(rotation).turns, -0.25);
    expect(find.text('Select end date'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(day(20))));
    await tester.pumpAndSettle();
    await tap('OK');
    final customRange = DateTimeRange(start: day(2), end: day(20));
    final customLabel = calendarRangeLabel(customRange);
    final caret = pickerIcon(PhosphorIconsRegular.caretDown);
    expect(
      tester.widget<Text>(find.text(customLabel)).textAlign,
      TextAlign.left,
    );
    expect(
      tester.getRect(find.text(customLabel)).left,
      closeTo(tester.getRect(picker).left + AppDimensions.space16, 1),
    );
    expect(
      tester.getRect(caret).right,
      closeTo(tester.getRect(picker).right - AppDimensions.space16, 1),
    );
    expect(find.text('Net cash flow (19 days)'), findsOneWidget);
    expect(find.text('+ Rp 15.500'), findsOneWidget);
    expect(find.text('Avg Rp 500/day'), findsOneWidget);
    expect(find.text('Prorated for 19 days'), findsOneWidget);
    expect(find.text('Rp 190.000'), findsOneWidget);
    expect(find.text('Rp 9.500 (100%)'), findsOneWidget);
    await tap('Week');
    expect(find.text(calendarRangeLabel(selected)), findsOneWidget);
    await tap('Custom');
    await tap(customLabel);
    expect(
      tester.widget<AppCalendar>(find.byType(AppCalendar)).selectedRange,
      customRange,
    );
    await tester.tap(find.byKey(ValueKey(day(5))));
    await tester.pumpAndSettle();
    await tap('Cancel');
    expect(find.text(customLabel), findsOneWidget);
    expect(find.text('Net cash flow (19 days)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Week shows seven dates and limits all cards to that week', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 990);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final current = calendarWeek(DateTime.now());
    final week = calendarWeek(DateUtils.addDaysToDate(current.start, -1));
    final monday = week.start;
    await tester.runAsync(() async {
      final cash = (await createCashWallet(db)).id;
      final bank = await db.walletsDao.addWallet(
        name: 'Other wallet',
        type: WalletType.bank,
        currency: 'IDR',
      );
      final categories = await db.select(db.categories).get();
      final food = categories
          .singleWhere((item) => item.name == 'Food & Drink')
          .id;
      final transport = categories
          .singleWhere((item) => item.name == 'Transport')
          .id;
      await db.budgetsDao.addBudget(
        name: 'Weekly food',
        currency: 'IDR',
        amountMinor: 10000,
        period: BudgetPeriod.weekly,
        walletIds: [cash],
        categoryId: food,
      );
      for (final (date, wallet, category, amount) in [
        (monday.subtract(const Duration(seconds: 1)), cash, food, 8000),
        (monday, cash, food, 1000),
        (DateUtils.addDaysToDate(monday, 2), cash, transport, 2000),
        (DateUtils.addDaysToDate(monday, 4), bank, food, 3000),
        (current.start.subtract(const Duration(seconds: 1)), cash, food, 4000),
        (current.start, cash, food, 9000),
      ]) {
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: wallet,
          categoryId: category,
          occurredAt: date,
          amountMinor: amount,
        );
      }
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: cash,
        occurredAt: monday,
        amountMinor: 15000,
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const AnalyticsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Next week'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    expect(find.text(calendarRangeLabel(week)), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      final day = DateUtils.addDaysToDate(monday, i);
      expect(
        find.text('${DateFormat.E('en').format(day)}\n${day.day}'),
        findsOneWidget,
      );
    }
    expect(find.text('+ Rp 5.000'), findsOneWidget);
    expect(find.text('Avg Rp 1.429/day'), findsOneWidget);
    expect(find.text('Rp 5.000 / Rp 10.000'), findsOneWidget);
    expect(find.text('Rp 8.000 (80%)'), findsOneWidget);
    expect(find.text('Rp 2.000 (20%)'), findsOneWidget);
    await tester.tap(find.text('Mon\n${monday.day}'));
    await tester.pumpAndSettle();
    expect(
      find.text('${DateFormat.yMMMd('en').format(monday)} · Rp 1.000 spent'),
      findsOneWidget,
    );
    expect(find.text('+ Rp 5.000'), findsOneWidget);
    expect(find.text('Rp 5.000 / Rp 10.000'), findsOneWidget);
    expect(find.text('Rp 8.000 (80%)'), findsOneWidget);
    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();
    expect(find.text(calendarRangeLabel(current)), findsOneWidget);
    expect(find.text('Rp 9.000 / Rp 10.000'), findsOneWidget);
    expect(find.text('Rp 9.000 (100%)'), findsOneWidget);
    expect(find.textContaining('· Rp 1.000 spent'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('Month clips calendar weeks and Year covers all twelve months', () {
    const month = AnalyticsPeriod.month;
    final december = month.bucketsFor(
      month.rangeStartingAt(DateTime(2026, 12)),
    );
    expect(december.map((range) => month.bucketLabel(range, last: false)), [
      '1–6',
      '7–13',
      '14–20',
      '21–27',
      '28–31',
    ]);
    const year = AnalyticsPeriod.year;
    final leap = year.bucketsFor(year.rangeStartingAt(DateTime(2024)));
    expect(leap.length, 12);
    expect(leap[1].end, DateTime(2024, 2, 29));
    expect(leap.last.end, DateTime(2024, 12, 31));
    expect(leap.fold<int>(0, (days, range) => days + range.dayCount), 366);
  });

  test('custom range partitions and limits respect calendar dates', () {
    final range = DateTimeRange(
      start: DateTime(2024, 2, 14),
      end: DateTime(2024, 3, 14),
    );
    expect(range.dayCount, 30);
    expect(range.proratedLimit(29000, BudgetPeriod.monthly, 15), 29935);
    expect(range.proratedLimit(36600, BudgetPeriod.yearly, 1), 3000);
    for (var days = 1; days <= 32; days++) {
      final dates = DateTimeRange(
        start: DateTime(2026, 12, 31),
        end: DateTime(2027, 1, days - 1),
      );
      final buckets = dates.trendBuckets;
      expect(buckets.length, days < 5 ? days : 5);
      expect(buckets.first.start, dates.start);
      expect(buckets.last.end, dates.end);
      for (var i = 1; i < buckets.length; i++) {
        expect(buckets[i].start, buckets[i - 1].endExclusive);
      }
    }
  });

  test('analytics respects calendar boundaries and elapsed days', () {
    const week = AnalyticsPeriod.week;
    expect(week.startOf(DateTime(2027, 1, 3)), DateTime(2026, 12, 28));
    expect(week.shift(DateTime(2026, 12, 28), 1), DateTime(2027, 1, 4));
    expect(week.daysThrough(DateTime(2026, 12, 28), DateTime(2027, 1, 1)), 5);
    expect(
      AnalyticsPeriod.month.daysThrough(DateTime(2024, 2), DateTime(2025)),
      29,
    );
    expect(
      AnalyticsPeriod.year.daysThrough(DateTime(2024), DateTime(2025)),
      366,
    );
  });

  testWidgets(
    'Quick dates use local calendar boundaries and closing discards changes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final today = DateTime(2026, 1, 1);
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        for (var n = 1; n <= 6; n++) {
          await db.walletsDao.addWallet(
            name: 'Bank $n',
            type: WalletType.bank,
            currency: 'IDR',
          );
        }
        for (final offset in [-30, -29, -3, 0, 3, 4, 30, 31]) {
          await db.transactionsDao.addEntry(
            type: TxType.expense,
            walletId: cash.id,
            amountMinor: 500,
            occurredAt: DateTime(2026, 1, 1 + offset, 23, 59),
          );
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDayProvider.overrideWithValue(today),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const TransactionHistoryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Filter transactions'));
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.byTooltip('Close')),
        findsNothing,
      );
      expect(
        find.descendant(of: sheet, matching: find.byType(Divider)),
        findsNothing,
      );
      for (final (label, count) in [
        ('Today', 1),
        ('This week', 3),
        ('This month', 4),
        ('Last 30 days', 3),
        ('All dates', 8),
      ]) {
        final pill = find.widgetWithText(FilterPill, label);
        await tap(pill);
        expect(tester.widget<FilterPill>(pill).selected, isTrue);
        expect(
          tester.getSize(pill).height,
          greaterThanOrEqualTo(AppDimensions.touchTarget),
        );
        expect(
          find.text(
            count == 1 ? 'Show 1 transaction' : 'Show $count transactions',
          ),
          findsOneWidget,
        );
      }
      await tap(find.widgetWithText(FilterPill, 'All 7 wallets'));
      await tester.enterText(find.byType(EditableText), 'Bank 6');
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(PickerChoiceRow, 'Bank 6'));
      await tap(find.text('Apply'));
      expect(find.text('Show 0 transactions'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsRegular.funnel), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('the history date filter includes the full last day', () {
    final filter = ChartHistoryFilter(
      dates: DateTimeRange(
        start: DateTime(2026, 1, 31, 9),
        end: DateTime(2026, 2, 1, 12),
      ),
    );
    expect(filter.query.from, DateTime(2026, 1, 31));
    expect(filter.query.toExclusive, DateTime(2026, 2, 2));
  });
}
