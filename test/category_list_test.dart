import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/budget.dart';
import 'package:UangKu/features/target/category_badge.dart';
import 'package:UangKu/features/target/target_page.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/money_text.dart';

import 'support/wallet_fixture.dart';

void main() {
  testWidgets('counts follow active categories and search only filters rows', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final all = (await tester.runAsync(
      () => db.categoriesDao.watchCategories().first,
    ))!;
    int count(CategoryType type) => all.where((row) => row.type == type).length;
    final expenses = count(CategoryType.expense);
    final income = count(CategoryType.income);
    final assets = count(CategoryType.asset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const TargetPage.categories(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Expense ($expenses)'), findsOneWidget);
    expect(find.text('Income ($income)'), findsOneWidget);
    expect(find.text('Assets ($assets)'), findsOneWidget);
    expect(find.text('Food & Drink'), findsOneWidget);
    expect(find.byType(MoneyText), findsNothing);
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Food & Drink'), findsNothing);
    expect(find.text('Expense ($expenses)'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Income ($income)'));
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsOneWidget);
    expect(find.byType(CategoryListBadge), findsNWidgets(income));
    expect(find.byType(MoneyText), findsNothing);
    await tester.tap(find.text('Assets ($assets)'));
    await tester.pumpAndSettle();
    expect(find.text('Gold'), findsOneWidget);
    expect(find.byType(CategoryListBadge), findsNWidgets(assets));
    expect(find.byType(MoneyText), findsNothing);
    final added = await tester.runAsync(
      () => db.categoriesDao.createUserCategory(
        name: 'Rare books',
        type: CategoryType.asset,
        glyph: CategoryGlyph.books,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Assets (${assets + 1})'), findsOneWidget);
    expect(find.text('Rare books'), findsOneWidget);
    final badge = find.descendant(
      of: find.byKey(ValueKey(added!.category.id)),
      matching: find.byType(CategoryEmoji),
    );
    expect(tester.widget<CategoryEmoji>(badge).glyph, CategoryGlyph.books);
    await tester.runAsync(
      () => db.categoriesDao.setArchived(added.category.id, true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Assets ($assets)'), findsOneWidget);
    expect(find.text('Rare books'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'only direct active limits appear and expense rows open budget actions',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int food;
      late int coffee;
      late int monthly;
      await tester.runAsync(() async {
        await createCashWallet(db);
        final categories = await db.categoriesDao
            .watchCategories(type: CategoryType.expense)
            .first;
        food = categories.firstWhere((c) => c.name == 'Food & Drink').id;
        coffee = categories.firstWhere((c) => c.name == 'Coffee').id;
        monthly = await db.budgetsDao.addBudget(
          name: 'Meals',
          categoryId: food,
          currency: 'IDR',
          amountMinor: 450000,
          period: BudgetPeriod.monthly,
        );
        await db.budgetsDao.addBudget(
          name: 'All',
          currency: 'IDR',
          amountMinor: 500000,
          period: BudgetPeriod.monthly,
        );
        await db.budgetsDao.addBudget(
          name: 'Cafe',
          categoryId: coffee,
          currency: 'USD',
          amountMinor: 1250,
          period: BudgetPeriod.weekly,
        );
        await db.budgetsDao.addBudget(
          name: 'Annual',
          categoryId: coffee,
          currency: 'USD',
          amountMinor: 40000,
          period: BudgetPeriod.yearly,
        );
        final old = await db.budgetsDao.addBudget(
          name: 'Inactive',
          categoryId: food,
          currency: 'IDR',
          amountMinor: 100000,
          period: BudgetPeriod.weekly,
        );
        await db.budgetsDao.setActive(old, false);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const TargetPage.categories(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MoneyText), findsNWidgets(3));
      expect(
        find.text('Budget: Rp 450.000/mo', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(r'Budget: $12,50/wk', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(r'Budget: $400/yr', findRichText: true), findsOneWidget);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Food & Drink'));
      expect(
        tester.widget<BudgetPage>(find.byType(BudgetPage)).budgetId,
        monthly,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(find.text('Groceries'));
      final page = tester.widget<BudgetPage>(find.byType(BudgetPage));
      expect(page.category?.category.name, 'Groceries');
      expect(page.budgetId, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(find.text('Coffee'));
      expect(find.text('Cafe (weekly, USD)'), findsOneWidget);
      expect(find.text('Annual (yearly, USD)'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
