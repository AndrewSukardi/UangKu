import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/database/wallet_funds.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/form_field_surface.dart';

void main() {
  setUp(() => initializeDateFormatting());
  AppDatabase open() {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    return db;
  }

  Future<int> expense(AppDatabase db, int id, int amount) =>
      db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: id,
        amountMinor: amount,
        occurredAt: DateTime.now(),
      );

  Matcher blocked(WalletWarning reason) => throwsA(
    isA<WalletWarningException>().having((e) => e.reason, 'reason', reason),
  );

  test(
    'a saved deficit persists after reopening, can improve and cannot grow',
    () async {
      final dir = await Directory.systemTemp.createTemp('wallet-reopen-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/wallet.sqlite');
      final old = AppDatabase(NativeDatabase(file));
      final id = (await createCashWallet(old)).id;
      await expense(old, id, 150);
      await old.close();

      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect((await db.walletsDao.getWallet(id))!.isEmergency, isFalse);
      expect((await db.walletsDao.getWalletBalance(id))!.balanceMinor, -150);
      await db.checkedWalletWrite(
        {id},
        () => db.transactionsDao.addEntry(
          type: TxType.income,
          walletId: id,
          amountMinor: 100,
          occurredAt: DateTime.now(),
        ),
      );
      await expectLater(
        db.checkedWalletWrite({id}, () => expense(db, id, 1)),
        blocked(WalletWarning.insufficient),
      );
      expect((await db.walletsDao.getWalletBalance(id))!.balanceMinor, -50);
    },
  );

  test(
    'an edit checks the difference and serializes competing expenses',
    () async {
      final db = open();
      final id = await db.walletsDao.addWallet(
        name: 'Checking',
        type: WalletType.bank,
        currency: 'IDR',
        initialBalanceMinor: 100,
      );
      final entry = await expense(db, id, 70);
      Future<void> edit(int amount) => db.checkedWalletWrite(
        {id},
        () => db.transactionsDao.updateEntry(
          entry,
          TransactionsCompanion(amountMinor: Value(amount)),
        ),
      );
      await edit(90);
      await expectLater(edit(101), blocked(WalletWarning.insufficient));
      expect((await db.transactionsDao.getEntry(entry))!.amountMinor, 90);
      Future<bool> spend() async {
        try {
          await db.checkedWalletWrite({id}, () => expense(db, id, 10));
          return true;
        } on WalletWarningException catch (issue) {
          expect(issue.reason, WalletWarning.insufficient);
          return false;
        }
      }

      expect(
        await Future.wait([spend(), spend()]),
        unorderedEquals([true, false]),
      );
      expect((await db.walletsDao.getWalletBalance(id))!.balanceMinor, 0);
    },
  );

  test('transfers include fees and emergency approval is per action', () async {
    final db = open();
    final other = await createCashWallet(db);
    final id = await db.walletsDao.addWallet(
      name: 'Buffer',
      type: WalletType.savings,
      currency: 'IDR',
      initialBalanceMinor: 100,
      isEmergency: true,
    );
    Future<int> transfer(int amount, Set<int> approved) =>
        db.checkedWalletWrite(
          {id},
          () => db.transactionsDao.addTransfer(
            fromWalletId: id,
            toWalletId: other.id,
            amountMinor: amount,
            feeMinor: 1,
            occurredAt: DateTime.now(),
          ),
          approvedEmergency: approved,
        );
    await expectLater(transfer(100, {}), blocked(WalletWarning.insufficient));
    await expectLater(transfer(99, {}), blocked(WalletWarning.emergency));
    expect(await db.select(db.transactions).get(), isEmpty);
    await transfer(99, {id});
    expect((await db.walletsDao.getWalletBalance(id))!.balanceMinor, 0);
    expect((await db.walletsDao.getWalletBalance(other.id))!.balanceMinor, 99);
  });

  test(
    'credit includes held principal and rejects even one unit over',
    () async {
      final db = open();
      final id = await db.walletsDao.addWallet(
        name: 'Card',
        type: WalletType.creditCard,
        currency: 'IDR',
        creditLimitMinor: 100,
        statementDay: 15,
        dueDay: 25,
        isEmergency: true,
      );
      await db.walletsDao.updateWallet(
        id,
        const WalletsCompanion(isEmergency: Value(true)),
      );
      expect((await db.walletsDao.getWallet(id))!.isEmergency, isFalse);
      await db.plansDao.createPlan(
        name: 'Laptop',
        kind: PlanKind.cardInstallment,
        walletId: id,
        currency: 'IDR',
        principalMinor: 80,
        startDate: DateTime.now(),
        lines: buildSchedule(
          principal: 80,
          termMonths: 2,
          firstDueDate: DateTime.now().add(const Duration(days: 30)),
        ),
      );
      await db.checkedWalletWrite({id}, () => expense(db, id, 20));
      await expectLater(
        db.checkedWalletWrite({id}, () => expense(db, id, 1)),
        blocked(WalletWarning.creditLimit),
      );
      expect((await db.walletsDao.getWalletBalance(id))!.usedCreditMinor, 100);
    },
  );

  test(
    'a recurring expense stays due when short, then posts once after income',
    () async {
      final db = open();
      final id = (await createCashWallet(db)).id;
      final dao = db.transactionsDao;
      await dao.createRule(
        type: TxType.expense,
        walletId: id,
        amountMinor: 80,
        frequency: RecurFreq.monthly,
        startDate: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(await dao.postDueRecurring(), 0);
      await dao.addEntry(
        type: TxType.income,
        walletId: id,
        amountMinor: 80,
        occurredAt: DateTime.now(),
      );
      expect(await dao.postDueRecurring(), 1);
      expect(await dao.postDueRecurring(), 0);
      expect((await db.walletsDao.getWalletBalance(id))!.balanceMinor, 0);
    },
  );

  for (final credit in [false, true]) {
    testWidgets(
      credit
          ? 'credit limit warning has no override'
          : 'income opens on the short wallet and emergency approval keeps the expense draft',
      (tester) async {
        final db = open();
        final wallet = (await tester.runAsync(() async {
          final id = await db.walletsDao.addWallet(
            name: 'Test wallet',
            type: credit ? WalletType.creditCard : WalletType.bank,
            isEmergency: !credit,
            currency: 'IDR',
            creditLimitMinor: credit ? 100 : null,
          );
          return db.walletsDao.getWallet(id);
        }))!;
        final categories = (await tester.runAsync(
          () => db.select(db.categories).get(),
        ))!;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () =>
                        TransactionPage.open(context, wallet: wallet),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String text) async {
          final button = find.text(text).last;
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await tap('Open');
        final form = tester
            .widget<TransactionEntryView>(find.byType(TransactionEntryView))
            .formData;
        form.setCategory(
          categories.firstWhere((c) => c.type == CategoryType.expense).id,
        );
        form.amount.value = 101;
        await tester.pumpAndSettle();
        await tap('Save');
        if (credit) {
          expect(find.text('Credit limit exceeded'), findsOneWidget);
          expect(find.text('Add income'), findsNothing);
          await tap('OK');
          expect(form.amount.value, 101);
          expect(
            (await tester.runAsync(() => db.select(db.transactions).get()))!,
            isEmpty,
          );
        } else {
          expect(find.text('Insufficient funds'), findsOneWidget);
          await tap('Cancel');
          expect(form.amount.value, 101);
          await tap('Save');
          await tap('Add income');
          final income = tester
              .widget<TransactionEntryView>(find.byType(TransactionEntryView))
              .formData;
          expect(income.type, TxType.income);
          expect(income.walletId, wallet.id);
          income.setCategory(
            categories.firstWhere((c) => c.type == CategoryType.income).id,
          );
          income.amount.value = 101;
          await tester.pumpAndSettle();
          await tap('Save');
          expect(form.amount.value, 101);
          await tap('Save');
          expect(find.text('Use emergency funds?'), findsOneWidget);
          await tap('Cancel');
          expect(
            (await tester.runAsync(() => db.select(db.transactions).get()))!,
            hasLength(1),
          );
          await tap('Save');
          await tap('Use funds');
          expect(find.text('Open'), findsOneWidget);
          expect(
            (await tester.runAsync(() => db.select(db.transactions).get()))!,
            hasLength(2),
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('adding and closing the emergency description persist on save', (
    tester,
  ) async {
    final db = open();
    await tester.runAsync(() => createCashWallet(db));
    Future<WalletWithIcon> savedWallet() async => (await tester.runAsync(
      () => db.walletsDao.watchWalletsWithIcon().first,
    ))!.single;
    var item = await savedWallet();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => WalletPage.edit(context, item),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final add = find.byTooltip('Add emergency fund');
    final remove = find.byTooltip('Remove emergency fund');
    final description = find.textContaining(
      'spending from this emergency fund',
    );
    expect(description, findsNothing);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(add, findsNothing);
    expect(description, findsOneWidget);
    expect(remove, findsOneWidget);
    final header = find.widgetWithText(FormFieldHeader, 'Emergency fund');
    expect(find.descendant(of: header, matching: remove), findsOneWidget);
    final surface = find.ancestor(
      of: description,
      matching: find.byType(FormFieldSurface),
    );
    expect(tester.getBottomLeft(header).dy, tester.getTopLeft(surface).dy);
    await tester.tap(find.text('Save Wallet'));
    await tester.pumpAndSettle();
    item = await savedWallet();
    expect(item.wallet.isEmergency, isTrue);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(description, findsOneWidget);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(header, findsNothing);
    expect(description, findsNothing);
    expect(add, findsOneWidget);
    expect((await savedWallet()).wallet.isEmergency, isTrue);
    await tester.tap(find.text('Save Wallet'));
    await tester.pumpAndSettle();
    expect((await savedWallet()).wallet.isEmergency, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
