import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/more/more_page.dart';
import 'package:UangKu/features/page/assets_page.dart';
import 'package:UangKu/features/wallet/wallet_history_row.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/app_calendar.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/number_pad.dart';

void main() {
  test(
    'funding, editing and removing a purchase maintain a single wallet expense',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final cash = (await createCashWallet(db)).id;
      final savings = await db.walletsDao.addWallet(
        name: 'Savings',
        type: WalletType.savings,
        currency: 'IDR',
        initialBalanceMinor: 5000000,
      );
      final gold =
          (await db.categoriesDao
                  .watchCategories(type: CategoryType.asset)
                  .first)
              .singleWhere((category) => category.name == 'Gold');
      final dao = db.assetPurchasesDao;
      Future<int> balance(int id) async =>
          (await db.walletsDao.getWalletBalance(id))!.balanceMinor;
      Future<void> save({
        int? id,
        int? wallet,
        int price = 2000000,
        String name = 'Bar',
      }) => dao.savePurchase(
        id: id,
        name: name,
        categoryId: gold.id,
        description: '  5 g  ',
        currency: 'IDR',
        walletId: wallet,
        amountMinor: price,
        purchasedOn: DateTime(2026, 2, 3),
      );

      await save(wallet: savings);
      final purchase = (await dao.watchPurchases().first).single;
      expect(purchase.categoryId, gold.id);
      expect(purchase.description, '5 g');
      expect(await balance(savings), 3000000);
      final entry =
          (await db.transactionsDao.watchTransactions(walletId: savings).first)
              .single;
      expect(entry.assetPurchase?.id, purchase.id);
      expect(entry.tx.id, purchase.transactionId);
      expect(entry.tx.note, contains('Bar'));
      expect(entry.tx.type, TxType.expense);
      expect(entry.tx.occurredAtDate, DateTime(2026, 2, 3));
      expect(entry.tx.description, '5 g');

      await save(id: purchase.id, wallet: savings, price: 1500000);
      expect(await balance(savings), 3500000);
      await save(id: purchase.id, wallet: cash, price: 1000000);
      expect(await balance(savings), 5000000);
      expect(await balance(cash), -1000000);
      expect((await db.select(db.transactions).getSingle()).id, entry.tx.id);
      await expectLater(
        save(id: purchase.id, wallet: savings, name: '  '),
        throwsException,
      );
      await expectLater(
        db.transactionsDao.updateEntry(
          entry.tx.id,
          const TransactionsCompanion(),
        ),
        throwsStateError,
      );
      expect(await balance(savings), 5000000);
      expect(await balance(cash), -1000000);

      await save(id: purchase.id);
      expect(await balance(cash), 0);
      expect(await db.select(db.transactions).get(), isEmpty);
      await save(id: purchase.id, wallet: savings);
      final linked = (await dao.watchPurchasesWithWallet().first).single;
      expect(linked.wallet?.id, savings);
      await db.transactionsDao.deleteEntry(linked.purchase.transactionId!);
      expect((await dao.watchPurchases().first).single.transactionId, isNull);
      expect(await balance(savings), 5000000);
      await save(id: purchase.id, wallet: savings);
      await dao.deletePurchase(purchase.id);
      expect(await balance(savings), 5000000);
      expect(await db.select(db.transactions).get(), isEmpty);
      expect(await dao.watchPurchases().first, isEmpty);
    },
  );

  test('asset wallets and categories must be compatible', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = (await createCashWallet(db)).id;
    final expense =
        (await db.categoriesDao
                .watchCategories(type: CategoryType.expense)
                .first)
            .first;
    Future<void> save({String currency = 'IDR', int? categoryId}) =>
        db.assetPurchasesDao.savePurchase(
          name: 'Bar',
          categoryId: categoryId,
          amountMinor: 500,
          walletId: cash,
          currency: currency,
          purchasedOn: DateTime(2026),
        );
    await expectLater(save(currency: 'USD'), throwsStateError);
    await expectLater(save(categoryId: expense.id), throwsStateError);
    await db.walletsDao.setArchived(cash, true);
    await expectLater(save(), throwsStateError);
    expect(await db.select(db.assetPurchases).get(), isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test(
    'gifts and custom asset categories persist without charging a wallet',
    () async {
      final directory = await Directory.systemTemp.createTemp('uangku-gifts-');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/assets.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      try {
        await db.assetPurchasesDao.savePurchase(
          name: 'Gift',
          currency: 'IDR',
          amountMinor: 2000000,
          purchasedOn: DateTime(2025, 1, 2),
        );
        final gift = await db.select(db.assetPurchases).getSingle();
        expect(gift.transactionId, isNull);
        expect(gift.amountMinor, 2000000);
        expect(gift.name, 'Gift');
        final custom = await db.categoriesDao.createUserCategory(
          name: 'Platinum',
          type: CategoryType.asset,
          glyph: CategoryGlyph.savings,
        );
        await db.assetPurchasesDao.savePurchase(
          id: gift.id,
          name: gift.name,
          amountMinor: gift.amountMinor,
          currency: gift.currency,
          purchasedOn: fromDbLocal(gift.purchasedOn),
          categoryId: custom.category.id,
          description: '1 g',
        );
      } finally {
        await db.close();
      }
      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final categories = await reopened.categoriesDao
          .watchCategories(type: CategoryType.asset)
          .first;
      expect(
        categories.map((c) => c.name),
        containsAll(['Gold', 'Silver', 'Platinum']),
      );
      final gift = await reopened.select(reopened.assetPurchases).getSingle();
      expect(
        gift.categoryId,
        categories.singleWhere((c) => c.name == 'Platinum').id,
      );
      expect(gift.description, '1 g');
      expect(await reopened.select(reopened.transactions).get(), isEmpty);
    },
  );

  testWidgets('create an asset category, pay from Cash, then mark as a gift', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final cash = (await tester.runAsync(() => createCashWallet(db)))!;
    await tester.runAsync(
      () => db.walletsDao.reconcileBalance(cash.id, 2000000),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const AssetsPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder field(String key) => find.descendant(
      of: find.byKey(ValueKey('asset-purchase-$key')),
      matching: find.byType(TextField),
    );
    await tap(find.byTooltip('Add purchase'));
    await tester.enterText(field('name'), 'Coin');
    await tap(find.byType(CategoryPickerField));
    expect(find.text('Gold'), findsOneWidget);
    expect(find.text('Silver'), findsOneWidget);
    await tap(find.byTooltip('Add category'));
    expect(find.text('Add Asset Category'), findsOneWidget);
    expect(find.text('Set a budget'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Platinum');
    await tester.pumpAndSettle();
    await tap(find.text('Save Category'));
    expect(find.text('Platinum'), findsOneWidget);
    await tester.enterText(field('description'), '2 g');
    await tap(field('price'));
    for (final digit in '2000000'.split('')) {
      await tap(
        find.descendant(of: find.byType(NumberPad), matching: find.text(digit)),
      );
    }
    await tap(find.byTooltip('Hide keypad'));
    await tap(find.text('Source wallet'));
    await tap(find.text('Cash'));
    await tap(find.text('Save purchase'));
    expect(find.text('Platinum · 2 g · Cash'), findsOneWidget);
    Future<int?> balance() async => (await tester.runAsync(
      () => db.walletsDao.getWalletBalance(cash.id),
    ))?.balanceMinor;
    expect(await balance(), 0);
    await tap(find.text('Coin'));
    expect(find.text('2 g'), findsOneWidget);
    await tap(find.text('Cash'));
    await tap(find.text('No wallet'));
    await tap(find.text('Save purchase'));
    expect(find.text('Platinum · 2 g'), findsOneWidget);
    expect(await balance(), 2000000);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'editing a wallet expense edits the linked asset without a second charge',
    (tester) async {
      await initializeDateFormatting('en');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final data = (await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final currency = (await db.select(db.currencies).get()).singleWhere(
          (unit) => unit.code == 'IDR',
        );
        await db.assetPurchasesDao.savePurchase(
          name: 'Gold bar',
          currency: 'IDR',
          amountMinor: 2000000,
          purchasedOn: DateTime.now(),
          walletId: cash.id,
        );
        final entry =
            (await db.transactionsDao.watchTransactions().first).single;
        return (entry: entry, currency: currency);
      }))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Center(
                child: WalletHistoryRow(
                  entry: data.entry,
                  walletId: data.entry.wallet.id,
                  currency: data.currency,
                  currencies: {'IDR': data.currency},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(WalletHistoryRow), const Offset(-140, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit purchase'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Gold bar'),
        'Gold ring',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save purchase'));
      await tester.tap(find.text('Save purchase'));
      await tester.pumpAndSettle();
      final updated = (await tester.runAsync(
        () => db.transactionsDao.watchTransactions().first,
      ))!.single;
      expect(updated.tx.id, data.entry.tx.id);
      expect(updated.tx.note, contains('Gold ring'));
      expect(updated.assetPurchase?.name, 'Gold ring');
      expect(updated.tx.amountMinor, 2000000);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('More logs and edits a purchase without posting a transaction', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const MorePage()),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder field(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

    expect(find.text('0 purchases'), findsOneWidget);
    await tap(find.text('Assets'));
    expect(find.text('No purchases yet.'), findsOneWidget);
    await tap(find.byTooltip('Add purchase'));
    final name = field('asset-purchase-name');
    await tester.enterText(name, 'Gold bar, 5 g');
    await tester.pumpAndSettle();

    final today = DateUtils.dateOnly(DateTime.now());
    final purchasedOn = DateTime(today.year, today.month, 1);
    await tap(field('asset-purchase-date'));
    expect(
      tester.widget<AppCalendar>(find.byType(AppCalendar)).selectedDate,
      today,
    );
    await tap(find.byKey(ValueKey(purchasedOn)));
    await tap(find.text('OK'));
    await tap(find.text('Currency *'));
    await tap(find.text(r'USD ($)'));

    final save = find.widgetWithText(FilledButton, 'Save purchase');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tap(field('asset-purchase-price'));
    for (final digit in ['1', '2', '0', ',', '5', '0']) {
      await tap(
        find.descendant(of: find.byType(NumberPad), matching: find.text(digit)),
      );
    }
    await tap(find.byTooltip('Hide keypad'));
    await tap(save);

    final saved = (await tester.runAsync(
      () => db.select(db.assetPurchases).getSingle(),
    ))!;
    expect(saved.name, 'Gold bar, 5 g');
    expect(saved.currency, 'USD');
    expect(saved.amountMinor, 12050);
    expect(fromDbLocal(saved.purchasedOn), purchasedOn);
    expect(
      find.text('USD 120,50 · ${DateFormat.yMMMd('en').format(purchasedOn)}'),
      findsOneWidget,
    );
    expect(
      await tester.runAsync(() => db.select(db.transactions).get()),
      isEmpty,
    );

    await tap(find.byType(CloseButton));
    expect(find.text('1 purchase'), findsOneWidget);
    await tap(find.text('Assets'));

    await tap(find.text('Gold bar, 5 g'));
    expect(find.text('Edit purchase'), findsOneWidget);
    await tester.enterText(name, 'Gold bar, 5 grams');
    await tester.pumpAndSettle();
    await tap(save);
    expect(find.text('Gold bar, 5 grams'), findsOneWidget);
    final edited = (await tester.runAsync(
      () => db.select(db.assetPurchases).getSingle(),
    ))!;
    expect(edited.id, saved.id);
    expect(edited.uuid, saved.uuid);
    expect(edited.amountMinor, saved.amountMinor);

    await tap(find.byTooltip('Delete purchase'));
    await tap(find.text('Cancel'));
    expect(find.text('Gold bar, 5 grams'), findsOneWidget);
    await tap(find.byTooltip('Delete purchase'));
    await tap(find.text('Delete'));
    expect(find.text('No purchases yet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test(
    'a fresh database creates and persists the indexed asset log',
    () async {
      final directory = await Directory.systemTemp.createTemp('uangku-assets-');
      final file = File(
        '${directory.path}${Platform.pathSeparator}wallet.sqlite',
      );
      addTearDown(() => directory.delete(recursive: true));
      final db = AppDatabase(NativeDatabase(file));
      try {
        final version = await db
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), db.schemaVersion);
        final walletId = (await createCashWallet(db)).id;
        await db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: walletId,
          amountMinor: 250000,
          occurredAt: DateTime(2026, 1, 1),
        );
        final dao = db.assetPurchasesDao;
        final index = await db
            .customSelect(
              "SELECT name FROM sqlite_schema WHERE name = 'ix_asset_purchases_date' AND type = 'index'",
            )
            .getSingle();
        expect(index.read<String>('name'), 'ix_asset_purchases_date');
        await dao.savePurchase(
          name: 'House',
          currency: 'IDR',
          amountMinor: 500000000,
          purchasedOn: DateTime(2022, 3, 10),
        );
        await dao.savePurchase(
          name: 'Gold',
          currency: 'IDR',
          amountMinor: 1500000,
          purchasedOn: DateTime(2026, 8, 21),
        );
        await expectLater(
          dao.savePurchase(
            name: 'Invalid price',
            currency: 'IDR',
            amountMinor: 0,
            purchasedOn: DateTime(2026, 8, 21),
          ),
          throwsException,
        );
        expect(
          (await db.walletsDao.getWalletBalance(walletId))?.balanceMinor,
          250000,
        );
      } finally {
        await db.close();
      }

      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final purchases = await reopened.assetPurchasesDao.watchPurchases().first;
      expect(purchases.map((purchase) => purchase.name), ['Gold', 'House']);
      expect(purchases.last.amountMinor, 500000000);
    },
  );
}
