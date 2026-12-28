import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/chart/chart_page.dart';
import 'package:UangKu/features/home/home_activity.dart';
import 'package:UangKu/features/home/home_balance.dart';
import 'package:UangKu/features/home/home_page.dart';
import 'package:UangKu/features/page/all_debt_page.dart';
import 'package:UangKu/features/page/debt_row.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/wallet/transaction_preview_dialog.dart';
import 'package:UangKu/router.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';
import 'package:UangKu/widgets/history_transaction_row.dart';
import 'package:UangKu/widgets/number_input_box.dart';

void main() {
  setUp(() => initializeDateFormatting());
  final today = DateTime(2026, 12, 8);

  testWidgets(
    'Overview totals default-currency wallets and leaves new transactions unfiltered',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 850);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final rentId = (await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final dollars = await db.walletsDao.addWallet(
          name: 'Dollars',
          type: WalletType.cash,
          currency: 'USD',
        );
        await db.walletsDao.addWallet(
          name: 'Bank',
          type: WalletType.bank,
          currency: 'IDR',
          initialBalanceMinor: 3000,
        );
        final rent = await (db.select(
          db.categories,
        )..where((c) => c.name.equals('Housing'))).getSingle();
        final dao = db.transactionsDao;
        await dao.addEntry(
          walletId: cash.id,
          type: TxType.income,
          amountMinor: 100000,
          occurredAt: DateTime(2026, 12, 1),
        );
        await dao.addEntry(
          walletId: cash.id,
          type: TxType.expense,
          categoryId: rent.id,
          note: 'Rent',
          amountMinor: 35000,
          occurredAt: DateTime(2026, 12, 8, 15, 30),
        );
        await dao.addEntry(
          walletId: dollars,
          type: TxType.income,
          amountMinor: 1000,
          occurredAt: DateTime(2026, 12, 7),
        );
        await dao.addTransfer(
          fromWalletId: cash.id,
          toWalletId: dollars,
          amountMinor: 15000,
          toAmountMinor: 100,
          occurredAt: DateTime(2026, 12, 6),
        );
        await dao.addEntry(
          walletId: cash.id,
          type: TxType.expense,
          amountMinor: 10000,
          note: 'Old',
          occurredAt: DateTime(2026, 11, 30),
        );
        for (final (day, note) in [
          (31, 'Later bill'),
          (9, 'First bill'),
          (45, 'Too far'),
        ]) {
          await dao.createRule(
            type: TxType.expense,
            walletId: cash.id,
            amountMinor: 5000,
            note: note,
            frequency: 'monthly',
            startDate: DateTime(2026, 12, day),
          );
        }
        return rent.id;
      }))!;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localDayProvider.overrideWithValue(today),
          timeFormatProvider.overrideWithValue(AppTimeFormat.hour12),
          budgetProgressProvider.overrideWith(
            (ref) => Stream.value([
              BudgetProgress(
                budgetId: 1,
                name: 'Rent',
                categoryId: rentId,
                currency: 'IDR',
                periodStart: '2026-12-01',
                periodEnd: '2026-12-31',
                budgetMinor: 50000,
                spentMinor: 35000,
                remainingMinor: 15000,
                usedPercent: 70,
                status: 'ok',
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: AppTheme.light, home: const HomePage()),
        ),
      );
      await tester.pumpAndSettle();
      Finder balanceText(String label) => find.descendant(
        of: find.byType(HomeBalance),
        matching: find.text(label),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.text('Set rates for USD'), findsOneWidget);
      await tap(balanceText('2 currencies'));
      expect(balanceText('Rp 43.000'), findsOneWidget);
      expect(balanceText('+ Rp 100.000'), findsOneWidget);
      expect(balanceText('- Rp 35.000'), findsOneWidget);
      expect(find.text('65% saved'), findsOneWidget);
      expect(find.text('70% used'), findsOneWidget);
      expect(find.text('Too far'), findsNothing);
      expect(
        tester.getTopLeft(find.text('First bill')).dy,
        lessThan(tester.getTopLeft(find.text('Later bill')).dy),
      );
      expect(find.byType(HistoryTransactionRow), findsNWidgets(3));
      expect(find.text('3:30 PM'), findsOneWidget);
      await tap(find.byTooltip('Hide balance'));
      expect(balanceText('Rp 43.000'), findsNothing);
      await tap(find.byTooltip('Show balance'));
      await tap(find.text('70% used'));
      expect(find.text('Spending breakdown'), findsOneWidget);
      expect(find.text('100% of spend'), findsOneWidget);
      Navigator.pop(tester.element(find.byType(BottomSheet)));
      await tester.pumpAndSettle();
      await tap(
        find.descendant(
          of: find.byType(RecentActivity),
          matching: find.text('Rent'),
        ),
      );
      expect(find.byType(TransactionPreviewDialog), findsOneWidget);
      await tap(find.text('Done'));
      await tap(balanceText('IDR balance only'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(balanceText('Rp 43.000'), findsOneWidget);
      for (final (label, type) in [
        ('Income', TxType.income),
        ('Expense', TxType.expense),
        ('Transfer', TxType.transfer),
      ]) {
        await tap(balanceText(label));
        final form = tester
            .widget<TransactionDateField>(find.byType(TransactionDateField))
            .formData;
        expect(form.type, type);
        expect(form.walletId, isNull);
        await tap(find.byType(CloseButton));
      }
      await tap(
        find.descendant(
          of: find.byType(RecentActivity),
          matching: find.text('View all'),
        ),
      );
      expect(
        tester.widget<ChartHistory>(find.byType(ChartHistory)).filter.walletId,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('See breakdown switches to the Analytics tab', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      await db.transactionsDao.addEntry(
        walletId: cash.id,
        type: TxType.expense,
        amountMinor: 5000,
        occurredAt: DateTime.now(),
      );
    });
    router.go('/home');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.text('See breakdown');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(AnalyticsPage), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final bar = tester.widget<FloatingBottomBar>(
      find.byType(FloatingBottomBar),
    );
    expect(bar.destinations[bar.selectedIndex].label, 'Analytics');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'empty wallets and a deficit on a small screen keep all sections readable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = (await tester.runAsync(() => createCashWallet(db)))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDayProvider.overrideWithValue(today),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.8)),
              child: child!,
            ),
            home: const HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No expenses this month.'), findsOneWidget);
      expect(find.text('No transactions yet.'), findsOneWidget);
      expect(find.text('No outstanding receivables.'), findsOneWidget);
      expect(find.text('No outstanding debts.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Transfer'))
            .onPressed,
        isNull,
      );
      await tester.runAsync(
        () => db.transactionsDao.addEntry(
          walletId: wallet.id,
          type: TxType.expense,
          amountMinor: 5000,
          occurredAt: today,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Deficit'), findsOneWidget);
      expect(find.text('100% of spend'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'Home shows the latest open loans and records payments and collections',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 850);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        await db.walletsDao.reconcileBalance(cash.id, 8000);
        final dao = db.transactionsDao;
        for (final (name, day) in [
          ('Dina', 1),
          ('Ayu', 2),
          ('Leo', 3),
          ('Dina', 4),
        ]) {
          await dao.lendMoney(
            walletId: cash.id,
            currency: 'IDR',
            counterparty: name,
            amountMinor: 2000,
            occurredAt: DateTime(2025, 11, day),
          );
        }
        await dao.borrowMoney(
          walletId: cash.id,
          currency: 'IDR',
          counterparty: 'Budi',
          amountMinor: 10000,
          occurredAt: DateTime(2025, 11, 5),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const HomePage()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder section(String title, String label) => find.descendant(
        of: find.widgetWithText(LatestLoans, title),
        matching: find.text(label),
      );
      Finder receivables(String label) => section('Latest receivables', label);
      Finder debts(String label) => section('Latest debts', label);
      expect(receivables('Ayu'), findsNothing);
      expect(
        tester.getTopLeft(receivables('Dina')).dy,
        lessThan(tester.getTopLeft(receivables('Leo')).dy),
      );
      expect(receivables('Rp 4.000'), findsOneWidget);
      expect(debts('Budi'), findsOneWidget);
      await tap(receivables('View all'));
      expect(find.byType(AllDebtPage), findsOneWidget);
      expect(find.text('Total owed to you'), findsOneWidget);
      expect(find.text('Ayu'), findsOneWidget);
      expect(find.text('Budi'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(debts('View all'));
      expect(find.byType(AllDebtPage), findsOneWidget);
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Total you owe'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(debts('Pay'));
      expect(find.text('Pay back debt'), findsOneWidget);
      await tap(find.text('Record payment'));
      expect(debts('No outstanding debts.'), findsOneWidget);
      await tap(receivables('Collect').first);
      expect(find.text('Collect repayment'), findsOneWidget);
      await tap(find.text('Record collection'));
      expect(receivables('Dina'), findsNothing);
      expect(receivables('Ayu'), findsOneWidget);
      expect(find.text('Collection recorded.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Upcoming payments prefill a card bill and confirm a recurring expense once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late DateTime due;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        await db.walletsDao.reconcileBalance(cash.id, 80000);
        final card = await db.walletsDao.addWallet(
          name: 'Visa',
          type: WalletType.creditCard,
          currency: 'IDR',
          initialBalanceMinor: -75000,
          creditLimitMinor: 500000,
          statementDay: 1,
          dueDay: 5,
        );
        due = (await db.walletsDao.getWalletBalance(card))!.dueDate!;
        await db.transactionsDao.createRule(
          walletId: cash.id,
          type: TxType.expense,
          amountMinor: 5000,
          note: 'Subscription',
          frequency: 'monthly',
          startDate: due,
          endDate: due,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDayProvider.overrideWithValue(due),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const HomePage()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder pay(String label) => find.descendant(
        of: find.widgetWithText(DebtRow, label),
        matching: find.text('Pay'),
      );
      await tap(pay('Visa'));
      expect(find.text('Pay credit card'), findsOneWidget);
      expect(
        tester
            .widget<NumberInputBox>(find.byType(NumberInputBox))
            .controller
            .displayText,
        '75.000',
      );
      await tap(find.byType(CloseButton));
      await tap(pay('Subscription'));
      await tap(find.text('Cancel'));
      expect(pay('Subscription'), findsOneWidget);
      await tap(pay('Subscription'));
      await tap(find.text('Record payment'));
      expect(pay('Subscription'), findsNothing);
      expect(find.text('Payment recorded.'), findsOneWidget);
      await tester.runAsync(() async {
        final expense = await db.select(db.transactions).getSingle();
        expect(expense.amountMinor, 5000);
        expect(expense.recurringRuleId, isNotNull);
        expect(
          (await db.select(db.recurringRules).getSingle()).isActive,
          isFalse,
        );
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test(
    'Recording a recurring bill advances one date, including custom and short months',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cash = await createCashWallet(db);
      final dao = db.transactionsDao;
      for (final custom in [false, true]) {
        final id = await dao.createRule(
          walletId: cash.id,
          type: TxType.expense,
          amountMinor: 5000,
          frequency: custom ? 'custom' : 'monthly',
          startDate: DateTime(2099, 1, 31),
          customDates: custom
              ? [DateTime(2099, 1, 31), DateTime(2099, 2, 18)]
              : const [],
        );
        Future<RecurringRule> rule() => (db.select(
          db.recurringRules,
        )..where((r) => r.id.equals(id))).getSingle();
        final first = await rule();
        final results = await Future.wait([
          dao.recordRecurringExpense(first),
          dao.recordRecurringExpense(first),
        ]);
        expect(results.where((ok) => ok), hasLength(1));
        final second = await rule();
        expect(second.nextDueDate, custom ? '2099-02-18' : '2099-02-28');
        expect(await dao.recordRecurringExpense(second), isTrue);
        if (custom) {
          expect((await rule()).isActive, isFalse);
        } else {
          expect((await rule()).nextDueDate, '2099-03-31');
        }
      }
      expect(await db.select(db.transactions).get(), hasLength(4));
    },
  );
}
