import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_emoji_picker.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';

void main() {
  testWidgets(
    'category tabs wrap in both directions and reveal the next icon',
    (tester) async {
      final picks = <int>[];
      Future<void> show(double width) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: CategoryPickerTabs(
                  allLabel: 'All',
                  loopOnOverflow: true,
                  groups: [
                    for (var i = 1; i <= 7; i++)
                      (label: 'Group $i', icon: Icons.home),
                  ],
                  onSelected: picks.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(390);
      final strip = find.byType(CarouselView);
      final bounds = tester.getRect(strip);
      final first = tester.getCenter(find.byTooltip('All'));
      final preview = find.byTooltip('Group 6');
      expect(tester.getCenter(preview).dx, closeTo(bounds.right, 1));
      expect(tester.getSize(preview).width, greaterThanOrEqualTo(48));
      await tester.tapAt(bounds.centerRight - const Offset(10, 0));
      await tester.pumpAndSettle();
      expect(picks, [6]);
      expect(
        tester.getRect(preview).right,
        lessThanOrEqualTo(bounds.right + 0.1),
      );
      expect(
        tester.getCenter(find.byTooltip('Group 1')).dx,
        closeTo(first.dx, 1),
      );

      for (final (dx, label) in [(110.0, 'Group 7'), (-110.0, 'Group 1')]) {
        await tester.drag(strip, Offset(dx, 0));
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(find.byTooltip(label)).dx,
          closeTo(first.dx, 1),
        );
      }
      expect(picks, [6]);
      await show(540);
      expect(strip, findsNothing);
      expect(find.byTooltip('All').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Group 7').hitTestable(), findsOneWidget);
      expect(
        DefaultTabController.of(
          tester.element(find.byTooltip('Group 6')),
        ).index,
        6,
      );
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await show(320);
      final narrow = tester.getRect(strip);
      final next = find.byTooltip('Group 4');
      expect(tester.getCenter(next).dx, closeTo(narrow.right, 1));
      await tester.tapAt(narrow.centerRight - const Offset(10, 0));
      await tester.pump();
      expect(picks, [6, 4]);
      expect(tester.getRect(next).right, lessThanOrEqualTo(narrow.right + 0.1));
    },
  );

  testWidgets(
    'category selections use expense and income colors in both themes',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (final (type, name) in [
        (CategoryType.expense, 'Housing'),
        (CategoryType.income, 'Salary'),
      ]) {
        final items = (await tester.runAsync(
          () => db.categoriesDao.watchCategoriesWithIcon(type: type).first,
        ))!;
        final selected = items.firstWhere((item) => item.category.name == name);
        for (final theme in [AppTheme.light, AppTheme.dark]) {
          final extra = theme.extension<ExtraColors>()!;
          final colors = type == CategoryType.expense
              ? extra.error
              : extra.success;
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: theme,
              home: Scaffold(
                body: CategoryPickerField(
                  type: type,
                  items: items,
                  selectedId: selected.category.id,
                  onSelected: (_) {},
                ),
              ),
            ),
          );
          await tester.tap(find.text(name));
          await tester.pumpAndSettle();
          final row = find.widgetWithText(PickerChoiceRow, name);
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          final surface = tester.widget<Material>(
            find.descendant(of: row, matching: find.byType(Material)).first,
          );
          expect(surface.color, colors.container);
          expect(
            (surface.shape! as RoundedRectangleBorder).side,
            BorderSide(color: colors.foreground),
          );
          final label = find.descendant(of: row, matching: find.text(name));
          expect(
            DefaultTextStyle.of(tester.element(label)).style.color,
            colors.onContainer,
          );
          final check = find.descendant(
            of: row,
            matching: find.byIcon(PhosphorIconsFill.checkCircle),
          );
          expect(tester.widget<Icon>(check).color, colors.foreground);
          final idle = find
              .byWidgetPredicate(
                (w) => w is PickerChoiceRow && w.selected == false,
              )
              .first;
          expect(
            tester
                .widget<Material>(
                  find
                      .descendant(of: idle, matching: find.byType(Material))
                      .first,
                )
                .color,
            theme.colorScheme.surfaceContainerLow,
          );
        }
      }
    },
  );

  test('shared budgets count only wallets in their currency', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final dao = db.budgetsDao;
    final cash = (await createCashWallet(db)).id;
    final secondIdr = await db.walletsDao.addWallet(
      name: 'Second IDR wallet',
      type: WalletType.cash,
      currency: 'IDR',
    );
    final thirdIdr = await db.walletsDao.addWallet(
      name: 'Third IDR wallet',
      type: WalletType.cash,
      currency: 'IDR',
    );
    final usd = await db.walletsDao.addWallet(
      name: 'USD wallet',
      type: WalletType.cash,
      currency: 'USD',
    );
    final now = DateTime.now();
    for (final (walletId, amount) in [
      (cash, 25000),
      (secondIdr, 12000),
      (thirdIdr, 8000),
      (usd, 500),
    ]) {
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: walletId,
        amountMinor: amount,
        occurredAt: now,
      );
    }

    final single = await dao.addBudget(
      name: 'Cash budget',
      currency: 'IDR',
      amountMinor: 100000,
      period: BudgetPeriod.monthly,
      walletId: cash,
    );
    final shared = await dao.addBudget(
      name: 'Shared budget',
      currency: 'IDR',
      amountMinor: 100000,
      period: BudgetPeriod.monthly,
    );
    final subset = await dao.addBudget(
      name: 'Selected wallets budget',
      currency: 'IDR',
      amountMinor: 100000,
      period: BudgetPeriod.monthly,
      walletIds: [cash, secondIdr],
    );
    expect((await dao.watchProgressFor(single).first)?.spentMinor, 25000);
    expect((await dao.watchProgressFor(shared).first)?.spentMinor, 45000);
    final selected = await dao.watchProgressFor(subset).first;
    expect(selected?.walletIds, unorderedEquals([cash, secondIdr]));
    expect(selected?.spentMinor, 37000);
    await expectLater(
      dao.addBudget(
        name: 'Mismatched budget',
        currency: 'IDR',
        amountMinor: 100000,
        period: BudgetPeriod.monthly,
        walletId: usd,
      ),
      throwsArgumentError,
    );
    await expectLater(
      dao.updateBudget(single, BudgetsCompanion(walletId: Value(usd))),
      throwsArgumentError,
    );
    expect((await dao.getBudget(single))?.walletId, cash);
    await expectLater(
      dao.updateBudget(
        subset,
        const BudgetsCompanion(),
        walletIds: [cash, usd],
      ),
      throwsArgumentError,
    );
    expect((await dao.watchProgressFor(subset).first)?.spentMinor, 37000);
    await dao.updateBudget(
      subset,
      const BudgetsCompanion(),
      walletIds: [thirdIdr],
    );
    expect((await dao.getBudgetWithWallets(subset))?.walletIds, [thirdIdr]);
    expect((await dao.watchProgressFor(subset).first)?.spentMinor, 8000);

    final unused = await db.walletsDao.addWallet(
      name: 'Unused wallet',
      type: WalletType.cash,
      currency: 'IDR',
    );
    await dao.updateBudget(
      subset,
      const BudgetsCompanion(),
      walletIds: [unused],
    );
    await db.walletsDao.deleteWallet(unused);
    final afterDelete = await dao.watchProgressFor(subset).first;
    expect(afterDelete?.walletIds, isEmpty);
    expect(afterDelete?.spentMinor, 0);
  });

  test('wallet selections can be changed after reopening a budget', () async {
    final directory = await Directory.systemTemp.createTemp('uangku_budget_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/budgets.sqlite');
    final previous = AppDatabase(NativeDatabase(file));
    final int budgetId;
    final int walletId;
    try {
      walletId = (await createCashWallet(previous)).id;
      budgetId = await previous.budgetsDao.addBudget(
        name: 'Existing budget',
        currency: 'IDR',
        amountMinor: 100000,
        period: BudgetPeriod.monthly,
      );
    } finally {
      await previous.close();
    }

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final dao = db.budgetsDao;
    expect((await dao.watchProgressFor(budgetId).first)?.walletIds, isNull);
    await dao.updateBudget(
      budgetId,
      const BudgetsCompanion(),
      walletIds: [walletId],
    );
    expect((await dao.watchProgressFor(budgetId).first)?.walletIds, [walletId]);
    expect(
      (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
        'user_version',
      ),
      db.schemaVersion,
    );
  });

  test('category picker ignores large emoji shifts in any direction', () {
    const size = PickerChoiceRow.iconDiameter / 2;
    for (final shift in const [
      Offset(0, -9),
      Offset(-8, -8),
      Offset(6, -7),
      Offset(0, 9),
    ]) {
      expect(CategoryEmoji.safeCorrection(shift, size), Offset.zero);
    }
    const small = Offset(0, 2);
    expect(CategoryEmoji.safeCorrection(small, size), small);
    expect(CategoryEmoji.safeCorrection(small, 10), Offset.zero);
  });

  for (final pixelRatio in [2.0, 2.625, 3.5]) {
    testWidgets(
      'category emojis center their visible pixels at ${pixelRatio}x',
      (tester) async {
        const glyphs = CategoryGlyph.values;
        const columns = 16;
        const tileSize = AppDimensions.space32;
        const gridKey = ValueKey('emoji-centering-grid');
        final rows = (glyphs.length + columns - 1) ~/ columns;
        tester.view.devicePixelRatio = pixelRatio;
        tester.view.physicalSize = Size(
          (columns + 1) * tileSize * pixelRatio,
          (rows + 1) * tileSize * pixelRatio,
        );
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: Center(
                child: RepaintBoundary(
                  key: gridKey,
                  child: SizedBox(
                    width: columns * tileSize,
                    child: Wrap(
                      children: [
                        for (final (index, glyph) in glyphs.indexed)
                          SizedBox.square(
                            dimension: tileSize,
                            child: Center(
                              child: CategoryEmoji(
                                glyph: glyph,
                                size: index.isEven
                                    ? AppDimensions.iconSize
                                    : AppDimensions.space24,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          final measurements = tester.widgetList<FutureBuilder<Offset>>(
            find.byType(FutureBuilder<Offset>),
          );
          expect(measurements, hasLength(glyphs.length));
          await Future.wait(measurements.map((widget) => widget.future!));
          await tester.pump();

          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(gridKey),
          );
          final image = await boundary.toImage(pixelRatio: pixelRatio);
          try {
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            final tilePixels = (tileSize * pixelRatio).round();
            for (final (index, glyph) in glyphs.indexed) {
              final tileX = (index % columns) * tilePixels;
              final tileY = (index ~/ columns) * tilePixels;
              var left = tilePixels;
              var top = tilePixels;
              var right = -1;
              var bottom = -1;
              for (var y = 0; y < tilePixels; y++) {
                final row = (tileY + y) * image.width + tileX;
                for (var x = 0; x < tilePixels; x++) {
                  if (pixels.getUint8((row + x) * 4 + 3) == 0) continue;
                  left = math.min(left, x);
                  top = math.min(top, y);
                  right = math.max(right, x);
                  bottom = y;
                }
              }
              expect(right, greaterThanOrEqualTo(left), reason: glyph.name);
              final size = index.isEven
                  ? AppDimensions.iconSize
                  : AppDimensions.space24;
              final inset = ((tileSize - size) * pixelRatio / 2).floor();
              expect(
                math.min(left, top),
                greaterThanOrEqualTo(inset),
                reason: glyph.name,
              );
              expect(
                math.max(right, bottom),
                lessThan(tilePixels - inset),
                reason: glyph.name,
              );
              expect(
                left + right + 1,
                closeTo(tilePixels, 2),
                reason: glyph.name,
              );
              expect(
                top + bottom + 1,
                closeTo(tilePixels, 2),
                reason: glyph.name,
              );
            }
          } finally {
            image.dispose();
          }
        });
      },
    );
  }

  test('new emoji choices belong to their spending sections', () {
    const choices = {
      CategoryGlyph.skewers: EmojiSection.food,
      CategoryGlyph.metro: EmojiSection.transport,
      CategoryGlyph.filmReel: EmojiSection.entertainment,
      CategoryGlyph.mall: EmojiSection.shopping,
      CategoryGlyph.installments: EmojiSection.debt,
      CategoryGlyph.milestone: EmojiSection.targets,
    };
    for (final MapEntry(key: glyph, value: section) in choices.entries) {
      expect(glyph.section, section);
      expect(CategoryGlyph.resolve(glyph.assetKey), glyph);
    }
    expect(CategoryGlyph.skewers.matches('sate'), isTrue);
    expect(CategoryGlyph.installments.matches('cicilan'), isTrue);
    expect(CategoryGlyph.resolve('emoji:grinning'), CategoryGlyph.grinning);
    expect(
      CategoryGlyph.resolve('emoji:indonesiaFlag'),
      CategoryGlyph.indonesiaFlag,
    );
  });

  test(
    'saved category drives budget spending and keeps its selected icon',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final expense = await db.categoriesDao.createUserCategory(
        name: '  Parking  ',
        type: CategoryType.expense,
        glyph: CategoryGlyph.parking,
      );
      final income = await db.categoriesDao.createUserCategory(
        name: 'Parking',
        type: CategoryType.income,
        glyph: CategoryGlyph.income,
      );
      final categories = await db.categoriesDao
          .watchCategoriesWithIcon(type: CategoryType.expense)
          .first;
      final parking = categories.singleWhere(
        (item) => item.category.id == expense.category.id,
      );
      final coffee = categories.singleWhere(
        (item) => item.category.name == 'Coffee',
      );
      expect(parking.category.name, 'Parking');
      expect(CategoryGlyph.resolve(parking.icon?.value), CategoryGlyph.parking);
      expect(coffee.icon?.value, CategoryGlyph.coffee.assetKey);
      expect(CategoryGlyph.resolve('phosphor:parking').emoji, '🅿️');
      expect(CategoryGlyph.resolve('food.png'), CategoryGlyph.tag);

      await expectLater(
        db.categoriesDao.createUserCategory(
          name: 'pArKiNg',
          type: CategoryType.expense,
          glyph: CategoryGlyph.parking,
        ),
        throwsStateError,
      );

      final budgetId = await db.budgetsDao.addBudget(
        name: 'Parking',
        currency: 'IDR',
        amountMinor: 100000,
        period: BudgetPeriod.monthly,
        categoryId: parking.category.id,
      );
      final wallet = await createCashWallet(db);
      final today = DateTime.now();
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: wallet.id,
        amountMinor: 25000,
        occurredAt: today,
        categoryId: expense.category.id,
      );
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: wallet.id,
        amountMinor: 12000,
        occurredAt: today,
        categoryId: coffee.category.id,
      );
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: wallet.id,
        amountMinor: 80000,
        occurredAt: today,
        categoryId: income.category.id,
      );

      final progress = await db.budgetsDao.watchProgressFor(budgetId).first;
      expect(progress?.spentMinor, 25000);
      expect(progress?.remainingMinor, 75000);
    },
  );

  testWidgets(
    'browses emoji sections and saves an everyday emoji found with bilingual search',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final categories = (await tester.runAsync(
        () => db.categoriesDao
            .watchCategoriesWithIcon(type: CategoryType.expense)
            .first,
      ))!;
      final transport = categories.firstWhere(
        (item) => item.category.name == 'Transport',
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.reset);
      CategoryWithIcon? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: CategoryPickerField(
                type: CategoryType.expense,
                items: categories,
                selectedId: transport.category.id,
                onSelected: (category) => picked = category,
              ),
            ),
          ),
        ),
      );

      final vehicle = find.byType(CategoryEmoji);
      final transportLabel = find.text('Transport');
      expect(
        tester.getSize(vehicle),
        const Size.square(AppDimensions.iconSize),
      );
      expect(tester.getCenter(vehicle).dy, tester.getCenter(transportLabel).dy);
      await tester.tap(transportLabel);
      await tester.pumpAndSettle();
      expect(find.byTooltip('All categories'), findsOneWidget);
      final indicator = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byType(CarouselView),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(
        (indicator.decoration as ShapeDecoration).shape,
        isA<StadiumBorder>(),
      );
      String firstGroup() => tester
          .widget<CategoryPickerTabs>(find.byType(CategoryPickerTabs))
          .groups
          .first
          .label;
      expect(firstGroup(), 'Money & finance');
      expect(find.text('Housing'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      final categorySearch = find.byWidgetPredicate(
        (widget) => widget is AppField && widget.hint == 'Search categories',
      );
      final everydayTab = find.byTooltip('Everyday spending');
      expect(
        tester.getCenter(everydayTab).dy,
        lessThan(tester.getCenter(categorySearch).dy),
      );
      await tester.tap(everydayTab);
      await tester.pumpAndSettle();
      expect(find.text('Food & Drink'), findsOneWidget);
      expect(find.text('Housing'), findsNothing);

      final addCategory = find.byTooltip('Add category');
      expect(
        find.ancestor(
          of: addCategory,
          matching: find.byType(PickerSheetHeader),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(addCategory).dy,
        lessThan(tester.getTopLeft(categorySearch).dy),
      );
      expect(find.text('Add new category'), findsNothing);

      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Insurance');
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 450);
      await tester.pumpAndSettle();
      expect(addCategory.hitTestable(), findsOneWidget);
      await tester.tap(addCategory);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      expect(find.text('Add Expense Category'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'Insurance',
      );
      expect(
        find.text(CategoryGlyph.insurance.emoji, findRichText: true),
        findsWidgets,
      );

      expect(find.byTooltip('Choose category emoji'), findsNothing);
      final emojiButton = find.bySemanticsLabel('Choose category emoji');
      final divider = find.byType(VerticalDivider);
      expect(
        tester.getSize(emojiButton),
        const Size.square(AppDimensions.touchTarget),
      );
      expect(tester.getTopRight(emojiButton).dx, tester.getTopLeft(divider).dx);
      expect(
        tester.getTopLeft(find.byType(EditableText)).dx,
        greaterThan(tester.getTopRight(divider).dx),
      );
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      await tester.tap(emojiButton);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      final pickerSearch = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Search emoji / Cari emoji',
      );
      expect(
        find.ancestor(of: pickerSearch, matching: find.byType(AppField)),
        findsOneWidget,
      );
      expect(firstGroup(), 'Money & finance');
      expect(find.text('Money & finance').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Smileys & people'), findsNothing);
      expect(find.byTooltip('Flags'), findsNothing);
      await tester.enterText(pickerSearch, 'bendera indonesia');
      await tester.pumpAndSettle();
      expect(find.text('No matching emoji'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      final animalsTab = find.descendant(
        of: find.byType(CategoryEmojiPicker),
        matching: find.byTooltip('Animals & nature'),
      );
      await tester.ensureVisible(animalsTab);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(animalsTab).dy,
        lessThan(tester.getCenter(pickerSearch).dy),
      );
      await tester.tap(animalsTab);
      await tester.pumpAndSettle();
      expect(find.text('Animals & nature').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Rabbit').hitTestable(), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.tap(pickerSearch);
      await tester.enterText(pickerSearch, 'rabbit');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rabbit').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(pickerSearch).controller?.text, isEmpty);
      await tester.enterText(pickerSearch, 'KELINCI');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rabbit').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Rabbit'));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        find.text(CategoryGlyph.rabbit.emoji, findRichText: true),
        findsOneWidget,
      );

      await tester.tap(find.text('Save Category'));
      await tester.pumpAndSettle();
      expect(picked?.category.name, 'Insurance');
      expect(picked?.icon?.value, CategoryGlyph.rabbit.assetKey);
    },
  );
}
