import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/more/more_page.dart';
import 'package:UangKu/features/page/all_debt_page.dart';
import 'package:UangKu/features/page/debt_filters.dart';
import 'package:UangKu/features/page/loans.dart';
import 'package:UangKu/theme/app_surface.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/reveal.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets('More opens All Debt, filters balances and records a repayment', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 850);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      await db.walletsDao.reconcileBalance(cash.id, 500000);
      final card = await db.walletsDao.addWallet(
        name: 'BNI Credit Card',
        type: WalletType.creditCard,
        currency: 'IDR',
        initialBalanceMinor: -1250000,
        creditLimitMinor: 2500000,
        statementDay: 1,
        dueDay: 5,
      );
      final balance = (await db.walletsDao.getWalletBalance(card))!;
      await db.creditCardsDao.saveStatement(
        walletId: card,
        statementDate: toDbLocal(balance.statementDate!).substring(0, 10),
        dueDate: toDbLocal(balance.dueDate!).substring(0, 10),
        minDueMinor: 125000,
      );
      final debt = await db.transactionsDao.borrowMoney(
        counterparty: 'Budi Santoso',
        walletId: cash.id,
        currency: 'IDR',
        amountMinor: 500000,
        occurredAt: DateTime(2025, 12, 19),
        note: 'Dinner split',
      );
      await db.transactionsDao.payDebt(
        planId: debt,
        walletId: cash.id,
        amountMinor: 150000,
        occurredAt: DateTime(2025, 12, 21),
      );
      final loan = await db.transactionsDao.lendMoney(
        counterparty: 'Dina',
        walletId: cash.id,
        currency: 'IDR',
        amountMinor: 610800,
        occurredAt: DateTime(2025, 12, 20),
      );
      await db.transactionsDao.receiveRepayment(
        planId: loan,
        amountMinor: 152700,
        occurredAt: DateTime(2025, 12, 21),
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.light, home: const MorePage()),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> filter(String type) async {
      await tap(find.byTooltip('Filter debt'));
      if (type == 'All') {
        await tap(find.text('Reset'));
        return;
      }
      await tap(find.widgetWithText(FilterPill, 'All types'));
      await tap(find.widgetWithText(FilterPill, type));
      await tap(find.text('Show 1 result'));
    }

    await tap(find.text('All Debts'));
    expect(find.byType(AllDebtPage), findsOneWidget);
    for (final (heading, name) in [
      ('Credit cards', 'BNI Credit Card'),
      ('Personal IOUs', 'Budi Santoso'),
      ('Owed to you', 'Dina'),
    ]) {
      final group = find.ancestor(
        of: find.text(heading),
        matching: find.byType(Reveal),
      );
      final card = find.ancestor(
        of: find.text(name),
        matching: find.byType(RaisedSurface),
      );
      expect(find.descendant(of: group, matching: card), findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.byType(Reveal)),
        findsNothing,
      );
    }
    expect(find.byType(FormTypeTabs), findsNothing);
    expect(find.byIcon(PhosphorIconsRegular.plus), findsNothing);
    expect(find.text('Rp 1.600.000'), findsOneWidget);
    expect(find.textContaining('Min. Rp 125.000'), findsOneWidget);
    expect(find.text('Dinner split · Dec 19'), findsOneWidget);
    expect(find.text('Rp 458.100'), findsNWidgets(2));
    expect(find.text('Dina'), findsOneWidget);
    expect(find.text('Collect'), findsOneWidget);
    expect(find.textContaining('% used'), findsNothing);
    expect(find.text('30% paid'), findsOneWidget);
    expect(find.text('25% collected'), findsOneWidget);
    final bars = find.byType(LinearProgressIndicator);
    expect(
      tester.widgetList<LinearProgressIndicator>(bars).map((bar) => bar.value),
      [.3, .25],
    );
    expect(tester.getSize(bars.first).height, 4);
    expect(
      tester.getTopLeft(bars.first).dy,
      greaterThan(tester.getBottomLeft(find.text('30% paid')).dy),
    );
    final heading = tester.getCenter(find.text('Owed to you'));
    final total = tester.getCenter(find.text('Rp 458.100').first);
    expect(total.dx, greaterThan(heading.dx));
    expect(total.dy, closeTo(heading.dy, 1));
    expect(find.byIcon(PhosphorIconsRegular.caretRight), findsNothing);
    await tester.tapAt(heading);
    await tester.tapAt(total);
    await tester.pumpAndSettle();
    expect(find.byType(AllDebtPage), findsOneWidget);

    await filter('Credit cards');
    expect(bars, findsNothing);
    expect(find.text('Budi Santoso'), findsNothing);
    expect(find.text('BNI Credit Card'), findsOneWidget);
    await tap(find.text('BNI Credit Card'));
    expect(find.text('No recorded transactions.'), findsOneWidget);
    await tap(find.text('Done'));
    await tap(find.text('Pay'));
    expect(find.text('Pay credit card'), findsOneWidget);
    expect(
      tester
          .widget<NumberInputBox>(find.byType(NumberInputBox))
          .controller
          .displayText,
      '1.250.000',
    );
    await tap(find.byType(CloseButton));
    await filter('Personal IOUs');
    expect(find.text('BNI Credit Card'), findsNothing);
    expect(find.text('Budi Santoso'), findsOneWidget);
    await tap(find.text('Budi Santoso'));
    expect(find.text('Borrowed from Budi Santoso'), findsOneWidget);
    expect(find.text('Transaction details'), findsOneWidget);
    expect(find.text('Disbursement'), findsOneWidget);
    expect(find.text('Dinner split'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.text('Payment history'), findsOneWidget);
    expect(find.text('Repayment to Budi Santoso'), findsOneWidget);
    expect(find.text('Borrowed from Budi Santoso'), findsNothing);
    expect(find.text('Repayment from Dina'), findsNothing);
    await tap(find.bySemanticsLabel('Transaction details, page 1 of 2'));
    expect(find.text('Disbursement'), findsOneWidget);
    await tap(find.text('Done'));
    await tap(find.text('Pay'));
    expect(find.text('Pay back debt'), findsOneWidget);
    await tap(find.text('Record payment'));
    expect(find.text('No outstanding personal IOUs.'), findsOneWidget);
    expect(bars, findsNothing);
    await filter('All');
    expect(find.text('BNI Credit Card'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsNothing);
    expect(find.text('Owed to you'), findsOneWidget);
    await tap(find.text('Dina'));
    expect(find.text('Lent to Dina'), findsOneWidget);
    await tap(find.bySemanticsLabel('Payment history, page 2 of 2'));
    await tap(find.text('Repayment from Dina'));
    expect(find.text('Transaction details'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);
    expect(find.text('No wallet'), findsWidgets);
    await tap(find.text('Done').hitTestable());
    await tap(find.text('Done'));
    await tap(find.text('Collect'));
    expect(find.text('Collect repayment'), findsOneWidget);
    expect(find.text('Dina'), findsOneWidget);
    final amount = find.descendant(
      of: find.byKey(const ValueKey('repayment-amount')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(amount).controller?.text, '458.100');
    await tap(find.text('Record collection'));
    expect(find.text('Collection recorded.'), findsOneWidget);
    expect(bars, findsNothing);
    expect(find.text('Dina'), findsNothing);
    expect(find.text('Owed to you'), findsNothing);
    expect(find.text('BNI Credit Card'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('single entries open History details directly from All Debt', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final card = await db.walletsDao.addWallet(
        name: 'Shop Visa',
        type: WalletType.creditCard,
        currency: 'IDR',
        creditLimitMinor: 1000000,
      );
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: card,
        amountMinor: 100000,
        occurredAt: DateTime(2025, 12, 18),
        note: 'Groceries',
        description: 'Weekly shop',
      );
      await db.transactionsDao.lendMoney(
        counterparty: 'Sari',
        walletId: cash.id,
        currency: 'IDR',
        amountMinor: 30000,
        occurredAt: DateTime(2025, 12, 19),
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const AllDebtPage()),
      ),
    );
    await tester.pumpAndSettle();
    for (final (row, title, detail) in [
      ('Shop Visa', 'Groceries', 'Weekly shop'),
      ('Sari', 'Lent to Sari', 'Disbursement'),
    ]) {
      await tester.ensureVisible(find.text(row));
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(find.text(detail), findsOneWidget);
      if (row == 'Sari') {
        await tester.drag(find.byType(PageView), const Offset(-300, 0));
        await tester.pumpAndSettle();
        expect(find.text('No collections yet.'), findsOneWidget);
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('combines wallet and month selections without duplicating IOUs', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 850);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = await createCashWallet(db);
      final bank = await db.walletsDao.addWallet(
        name: 'Bank One',
        type: WalletType.bank,
        currency: 'IDR',
      );
      final second = await db.walletsDao.addWallet(
        name: 'Bank Two',
        type: WalletType.bank,
        currency: 'IDR',
      );
      for (final (person, wallet, month, amount) in [
        ('Dina', cash.id, 1, 12000),
        ('Dina', bank, 1, 3000),
        ('Tari', second, 3, 40000),
        ('Leo', second, 2, 2000),
        ('Andy', cash.id, 1, 9000),
      ]) {
        await db.transactionsDao.borrowMoney(
          walletId: wallet,
          counterparty: person,
          currency: 'IDR',
          amountMinor: amount,
          occurredAt: DateTime(2025, month, 6),
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const AllDebtPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    expect(find.text('Rp 66.000'), findsNWidgets(2));
    await tap(find.byTooltip('Filter debt'));
    expect(find.text('All wallets'), findsOneWidget);
    expect(find.text('All dates'), findsOneWidget);
    for (final label in [
      'Credit cards',
      'Personal IOUs',
      'Bank One',
      'Bank Two',
      'Months',
    ]) {
      await tap(find.widgetWithText(FilterPill, label));
    }
    for (final month in ['January 2025', 'March 2025']) {
      await tap(find.widgetWithText(PickerChoiceRow, month));
    }
    await tap(find.text('Apply'));
    await tap(find.text('Show 2 results'));
    expect(find.text('Dina'), findsOneWidget);
    expect(find.text('Tari'), findsOneWidget);
    expect(find.text('Leo'), findsNothing);
    expect(find.text('Andy'), findsNothing);
    expect(find.text('Rp 55.000'), findsNWidgets(2));
    await tap(find.byTooltip('Filter debt'));
    expect(find.text('3 active'), findsOneWidget);
    await tap(find.text('All wallets'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rp 55.000'), findsNWidgets(2));
    await tap(find.byTooltip('Filter debt'));
    await tap(find.text('Reset'));
    expect(find.text('Rp 66.000'), findsNWidgets(2));
    await tap(find.byTooltip('Filter debt'));
    await tap(find.widgetWithText(FilterPill, 'Today'));
    await tap(find.text('Show 0 results'));
    expect(find.text('No debts match these filters.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('date filters include both endpoints and skip undated balances', () {
    final dates = DebtFilters(
      range: DateTimeRange(
        start: DateTime(2025, 2, 1),
        end: DateTime(2025, 2, 28),
      ),
    );
    expect(dates.matchesDate(DateTime(2025, 2, 1)), isTrue);
    expect(dates.matchesDate(DateTime(2025, 2, 28, 23, 59)), isTrue);
    expect(dates.matchesDate(DateTime(2025, 3, 1)), isFalse);
    expect(dates.matchesDate(null), isFalse);
    expect(const DebtFilters().matchesDate(null), isTrue);
  });

  testWidgets(
    'Owed to you filters lending wallets and dates on All Debt and Loans',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 850);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        final bank = await db.walletsDao.addWallet(
          name: 'Main bank',
          type: WalletType.bank,
          currency: 'IDR',
        );
        await db.walletsDao.addWallet(
          name: 'Visa',
          type: WalletType.creditCard,
          currency: 'IDR',
          initialBalanceMinor: -70000,
        );
        await db.transactionsDao.borrowMoney(
          counterparty: 'Leo',
          walletId: bank,
          currency: 'IDR',
          amountMinor: 10000,
          occurredAt: DateTime(2025, 1, 6),
        );
        for (final (person, wallet, month, amount) in [
          ('Dina', cash.id, 2, 12000),
          ('Dina', bank, 2, 3000),
          ('Tari', bank, 3, 40000),
          ('Andy', cash.id, 2, 9000),
        ]) {
          await db.transactionsDao.lendMoney(
            walletId: wallet,
            counterparty: person,
            currency: 'IDR',
            amountMinor: amount,
            occurredAt: DateTime(2025, month, 6),
          );
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const AllDebtPage()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> pick(String label) async {
        await tap(find.widgetWithText(FilterPill, label));
      }

      Future<void> pickFebruary() async {
        await pick('Months');
        await tap(find.widgetWithText(PickerChoiceRow, 'February 2025'));
        await tap(find.text('Apply'));
      }

      await tap(find.byTooltip('Filter debt'));
      await pick('Owed to you');
      await tap(find.text('Show 3 results'));
      expect(find.text('Total owed to you'), findsOneWidget);
      expect(find.text('Rp 64.000'), findsNWidgets(2));
      expect(find.text('Collect'), findsNWidgets(3));
      expect(find.text('Pay'), findsNothing);
      expect(find.text('Visa'), findsNothing);
      expect(find.text('Leo'), findsNothing);

      await tap(find.byTooltip('Filter debt'));
      await pick('Credit cards');
      await tap(find.text('Show 4 results'));
      expect(find.text('Visa'), findsOneWidget);
      expect(find.text('Leo'), findsNothing);
      expect(find.text('Rp 64.000'), findsOneWidget);
      expect(find.text('Collect'), findsNWidgets(3));
      expect(find.text('Pay'), findsOneWidget);
      expect(find.text('Rp 70.000'), findsNWidgets(3));

      await tap(find.byTooltip('Filter debt'));
      await pick('Main bank');
      await pickFebruary();
      await tap(find.text('Show 1 result'));
      expect(find.text('Dina'), findsOneWidget);
      expect(find.text('Collect'), findsOneWidget);
      expect(find.text('Rp 15.000'), findsNWidgets(3));
      expect(find.text('No debts match these filters.'), findsNothing);
      expect(find.text('Tari'), findsNothing);
      expect(find.text('Andy'), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const LoansPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tap(find.text('Owed to me'));
      await tap(find.byTooltip('Filter receivables'));
      await pick('Main bank');
      await pickFebruary();
      await tap(find.text('Show 1 receivable'));
      expect(find.text('Dina'), findsOneWidget);
      expect(find.text('Tari'), findsNothing);
      expect(find.text('Andy'), findsNothing);
      expect(find.text('Collect all'), findsNothing);
      await tap(find.byTooltip('Filter receivables'));
      expect(find.text('Main bank'), findsOneWidget);
      expect(find.text('February 2025'), findsOneWidget);
      await tap(find.text('Reset'));
      expect(find.text('Tari'), findsOneWidget);
      expect(find.text('Andy'), findsOneWidget);
      expect(find.text('Collect all'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'narrow dark view separates currencies and disables unbilled payments',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(303, 700);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int card;
      await tester.runAsync(() async {
        final cash = await createCashWallet(db);
        card = await db.walletsDao.addWallet(
          name: 'Travel Visa',
          type: WalletType.creditCard,
          currency: 'USD',
          statementDay: 25,
          dueDay: 15,
        );
        await db.transactionsDao.borrowMoney(
          counterparty: 'Budi Santoso',
          walletId: cash.id,
          currency: 'IDR',
          amountMinor: 350000,
          occurredAt: DateTime(2025, 12, 19),
        );
        await db.transactionsDao.lendMoney(
          counterparty: 'Dina Putri',
          walletId: cash.id,
          currency: 'IDR',
          amountMinor: 125000,
          occurredAt: DateTime(2025, 12, 20),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            walletBalancesProvider.overrideWith(
              (ref) => Stream.value([
                WalletBalance(
                  walletId: card,
                  name: 'Travel Visa',
                  type: WalletType.creditCard,
                  currency: 'USD',
                  balanceMinor: -1250,
                  statementBalanceMinor: 0,
                  statementDate: DateTime(2026, 11, 25),
                  statementDay: 25,
                  dueDay: 15,
                ),
              ]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const AllDebtPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('USD 12,50'), findsNWidgets(3));
      expect(find.text('IDR 350.000'), findsNWidgets(3));
      expect(find.textContaining('% used'), findsNothing);
      expect(find.text('0% paid'), findsOneWidget);
      expect(find.text('0% collected'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('Collect')).dy,
        greaterThan(tester.getBottomLeft(find.text('Dina Putri')).dy),
      );
      expect(find.text('Unbilled · Closes Dec 25'), findsOneWidget);
      expect(find.text('Collect'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Pay').first,
            )
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Budi Santoso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budi Santoso'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Payment history, page 2 of 2'));
      await tester.pumpAndSettle();
      expect(find.text('No payments yet.'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Filter debt'));
      await tester.pumpAndSettle();
      final months = find.widgetWithText(FilterPill, 'Months');
      await tester.ensureVisible(months);
      await tester.tap(months);
      await tester.pumpAndSettle();
      expect(find.text('Choose months'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
