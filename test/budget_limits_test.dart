import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/budget.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

void main() {
  setUp(() => initializeDateFormatting());

  test(
    'projections use the expense cycle, wallet scope, currency and category tree',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cash = await createCashWallet(db);
      final bank = await db.walletsDao.addWallet(
        name: 'Bank',
        type: WalletType.bank,
        currency: 'IDR',
      );
      final dollars = await db.walletsDao.addWallet(
        name: 'Dollars',
        type: WalletType.cash,
        currency: 'USD',
      );
      final parent = await db.categoriesDao.addCategory(
        name: 'Commute',
        type: CategoryType.expense,
      );
      final child = await db.categoriesDao.addCategory(
        name: 'Bus pass',
        type: CategoryType.expense,
        parentId: parent,
      );
      final budgets = db.budgetsDao;
      await budgets.addBudget(
        name: 'Commute',
        currency: 'IDR',
        amountMinor: 100,
        period: BudgetPeriod.monthly,
        categoryId: parent,
        walletIds: {cash.id},
        startDay: 15,
      );
      await budgets.addBudget(
        name: 'Commute USD',
        currency: 'USD',
        amountMinor: 5,
        period: BudgetPeriod.monthly,
        categoryId: parent,
      );
      await budgets.addBudget(
        name: 'Week',
        currency: 'IDR',
        amountMinor: 95,
        period: BudgetPeriod.weekly,
        walletId: cash.id,
      );
      final retired = await budgets.addBudget(
        name: 'Inactive',
        currency: 'IDR',
        amountMinor: 1,
        period: BudgetPeriod.monthly,
      );
      await budgets.setActive(retired, false);
      final date = DateTime(2024, 3, 1);
      for (final (id, occurredAt, amount) in [
        (cash.id, DateTime(2024, 2, 14), 500),
        (cash.id, DateTime(2024, 2, 29), 80),
        (cash.id, DateTime(2024, 3, 15), 500),
        (bank, date, 500),
        (dollars, date, 1),
      ]) {
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: id,
          categoryId: child,
          amountMinor: amount,
          occurredAt: occurredAt,
        );
      }
      Future<List<String>> names(int wallet, int? category, int amount) async =>
          (await budgets.expenseOverruns(
            walletId: wallet,
            categoryId: category,
            charges: [(date: date, amountMinor: amount)],
          )).map((e) => e.budget.name).toList();
      expect(await names(cash.id, child, 15), isEmpty);
      expect(await names(cash.id, child, 20), ['Week']);
      expect(
        await names(cash.id, child, 21),
        unorderedEquals(['Week', 'Commute']),
      );
      expect(await names(cash.id, null, 21), ['Week']);
      expect(await names(bank, child, 1000), isEmpty);
      expect(await names(dollars, child, 4), isEmpty);
      expect(await names(dollars, child, 5), ['Commute USD']);
      final results = await budgets.expenseOverruns(
        walletId: cash.id,
        categoryId: child,
        charges: [
          (date: date, amountMinor: 10),
          (date: DateTime(2024, 3, 6), amountMinor: 15),
        ],
      );
      expect(results.single.budget.periodStart, '2024-02-15');
      expect(results.single.budget.spentMinor, 80);
      expect(results.single.projectedMinor, 105);
    },
  );

  Future<void> launch(
    WidgetTester tester,
    AppDatabase db,
    void Function(BuildContext) open,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'category limits save separately and pick wallets only within each currency',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final (category, usd) = (await tester.runAsync(() async {
        await createCashWallet(db);
        final id = await db.walletsDao.addWallet(
          name: 'Dollars',
          type: WalletType.cash,
          currency: 'USD',
        );
        await db.walletsDao.addWallet(
          name: 'Travel',
          type: WalletType.bank,
          currency: 'USD',
        );
        return (
          await (db.select(
            db.categories,
          )..where((c) => c.name.equals('Housing'))).getSingle(),
          id,
        );
      }))!;
      await launch(
        tester,
        db,
        (context) => BudgetPage.open(
          context,
          category: CategoryWithIcon(category, null),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> enter(String code, String value) async {
        await tap(find.text('Spending limit ($code) *'));
        for (final digit in value.split('')) {
          await tester.tap(
            find.descendant(
              of: find.byType(NumberPad),
              matching: find.text(digit),
            ),
          );
          await tester.pumpAndSettle();
        }
        await tap(find.byTooltip('Hide keypad'));
      }

      final toggle = find.widgetWithText(FilterPill, 'USD');
      final save = find.widgetWithText(FilledButton, 'Save budget');
      await enter('IDR', '50000');
      await tap(toggle);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await enter('USD', '12,50');
      await tap(toggle);
      expect(find.text('Spending limit (USD) *'), findsNothing);
      await tap(toggle);
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tap(find.text('All USD wallets'));
      expect(find.widgetWithText(WalletPickerRow, 'Cash'), findsNothing);
      await tap(find.widgetWithText(WalletPickerRow, 'Travel'));
      await tap(find.widgetWithText(FilledButton, 'Apply'));
      await tap(save);
      expect(find.text('Open'), findsOneWidget);
      final saved = (await tester.runAsync(() => db.select(db.budgets).get()))!;
      expect(saved.map((b) => b.categoryId), [category.id, category.id]);
      expect(
        {for (final b in saved) b.currency: b.amountMinor},
        {'IDR': 50000, 'USD': 1250},
      );
      final dollar = saved.singleWhere((b) => b.currency == 'USD');
      final details = await tester.runAsync(
        () => db.budgetsDao.getBudgetWithWallets(dollar.id),
      );
      expect(details!.walletIds, [usd]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'over-budget confirmation preserves the draft and saves once on demand',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final (cash, category) = (await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final category = await (db.select(
          db.categories,
        )..where((c) => c.name.equals('Housing'))).getSingle();
        await db.walletsDao.reconcileBalance(cash.id, 200000);
        await db.budgetsDao.addBudget(
          name: 'Housing',
          currency: 'IDR',
          amountMinor: 100000,
          period: BudgetPeriod.monthly,
          categoryId: category.id,
        );
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: cash.id,
          categoryId: category.id,
          amountMinor: 80000,
          occurredAt: DateTime.now(),
        );
        return (cash, category);
      }))!;
      await launch(
        tester,
        db,
        (context) => TransactionPage.open(context, wallet: cash),
      );
      final form = tester
          .widget<TransactionDateField>(find.byType(TransactionDateField))
          .formData;
      form.setCategory(category.id);
      form.amount.value = 30000;
      await tester.pumpAndSettle();
      Future<void> press(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await press('Save');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Used Rp 80.000 of Rp 100.000'), findsOneWidget);
      expect(find.text('After saving Rp 110.000'), findsOneWidget);
      expect(find.text('Rp 10.000 over limit'), findsOneWidget);
      await press('Cancel');
      expect(form.amount.value, 30000);
      expect(form.categoryId, category.id);
      expect(
        (await tester.runAsync(() => db.select(db.transactions).get()))!.length,
        1,
      );
      await press('Save');
      await press('Save anyway');
      expect(find.text('Open'), findsOneWidget);
      expect(
        (await tester.runAsync(() => db.select(db.transactions).get()))!.length,
        2,
      );

      await press('Open');
      final next = tester
          .widget<TransactionDateField>(find.byType(TransactionDateField))
          .formData;
      next.setCategory(category.id);
      next.amount.value = 1000;
      await tester.pumpAndSettle();
      await press('Save');
      expect(find.text('Used Rp 110.000 of Rp 100.000'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(next.amount.value, 1000);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
