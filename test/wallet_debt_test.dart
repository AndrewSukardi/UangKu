import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/wallet/wallet_page.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/wallet_card.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets(
    'an unbilled purchase shows the next 15th and waits for closing',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var today = DateTime(2026, 12, 24);
      late WalletBalance open, closed;
      await tester.runAsync(() async {
        final cash = (await createCashWallet(db)).id;
        final card = await db.walletsDao.addWallet(
          name: 'BNI Credit Card',
          type: WalletType.creditCard,
          currency: 'IDR',
          statementDay: 25,
          dueDay: 15,
          creditLimitMinor: 9,
        );
        await db.walletsDao.reorder([card, cash]);
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: card,
          amountMinor: 5000,
          occurredAt: today,
          note: 'Housing',
        );
        open = (await db.walletsDao.getWalletBalance(card, asOf: today))!;
        closed = (await db.walletsDao.getWalletBalance(
          card,
          asOf: DateTime(2026, 12, 25),
        ))!;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localDayProvider.overrideWith((ref) => today),
            walletBalancesProvider.overrideWith(
              (ref) => Stream.value([
                ref.watch(localDayProvider).day == 24 ? open : closed,
              ]),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Credit · Due 15 Jan'), findsOneWidget);
      await tester.tap(find.text('Debt'));
      await tester.pumpAndSettle();
      expect(find.text('Unbilled balance'), findsOneWidget);
      expect(find.text('Rp 5.000'), findsOneWidget);
      expect(find.text('Dec 25, 2026'), findsOneWidget);
      expect(find.text('Due Jan 15'), findsOneWidget);
      final pay = find.widgetWithText(FilledButton, 'Pay bill');
      expect(tester.widget<FilledButton>(pay).onPressed, isNull);
      today = DateTime(2026, 12, 25);
      ProviderScope.containerOf(
        tester.element(pay),
        listen: false,
      ).invalidate(localDayProvider);
      await tester.pumpAndSettle();
      expect(find.text('Unbilled balance'), findsNothing);
      expect(find.text('Incoming statement'), findsOneWidget);
      expect(find.text('Due Jan 15'), findsOneWidget);
      expect(tester.widget<FilledButton>(pay).onPressed, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Debt omits other cards and never estimates a minimum payment', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final cash = (await createCashWallet(db)).id;
      final card = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.creditCard,
        currency: 'IDR',
        initialBalanceMinor: -500000,
        dueDay: 31,
      );
      final other = await db.walletsDao.addWallet(
        name: 'Other',
        type: WalletType.creditCard,
        currency: 'IDR',
      );
      await db.walletsDao.reorder([card, other, cash]);
      for (final id in [card, other]) {
        final plan = await db.plansDao.createPlan(
          name: 'Purchase',
          kind: PlanKind.cardInstallment,
          walletId: id,
          currency: 'IDR',
          principalMinor: 100000,
          startDate: DateTime.now(),
          lines: buildSchedule(
            principal: 100000,
            termMonths: 1,
            firstDueDate: DateTime.now(),
          ),
        );
        if (id == card) {
          final line = (await db.plansDao.watchPayments(plan).first).single;
          await db.plansDao.skipAutomaticPayment(line.id);
        }
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(theme: AppTheme.dark, home: const WalletPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Debt'));
    await tester.pumpAndSettle();
    expect(find.text('Not provided'), findsOneWidget);
    expect(find.text('0 active'), findsOneWidget);
    expect(find.text('No active installments.'), findsOneWidget);
    expect(find.text('Purchase'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'credit card debt shows the bill and the active schedule for this card',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 850);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime.now();
      late int card, cash;
      late DateTime due;
      await tester.runAsync(() async {
        cash = (await createCashWallet(db)).id;
        card = await db.walletsDao.addWallet(
          name: 'Visa',
          type: WalletType.creditCard,
          currency: 'IDR',
          creditLimitMinor: 10000000,
          statementDay: 1,
          dueDay: 5,
        );
        await db.walletsDao.reorder([card, cash]);
        final balance = (await db.walletsDao.getWalletBalance(card))!;
        final closed = balance.statementDate!;
        due = balance.dueDate!;
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: card,
          amountMinor: 800000,
          occurredAt: closed,
        );
        await db.creditCardsDao.saveStatement(
          walletId: card,
          statementDate: toDbLocal(closed).substring(0, 10),
          dueDate: toDbLocal(due).substring(0, 10),
          minDueMinor: 125000,
        );
        final plan = await db.plansDao.createPlan(
          name: 'Tokopedia Electronics',
          kind: PlanKind.cardInstallment,
          walletId: card,
          currency: 'IDR',
          principalMinor: 1800000,
          startDate: closed,
          lines: buildSchedule(
            principal: 1800000,
            termMonths: 4,
            firstDueDate: closed,
          ),
        );
        final first = (await db.plansDao.watchPayments(plan).first).first;
        await db.plansDao.recordPayment(paymentId: first.id, paidAt: closed);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('See all'), findsOneWidget);
      expect(find.text('Pay bill'), findsNothing);
      await tester.tap(find.text('Debt'));
      await tester.pumpAndSettle();
      expect(find.text('See all'), findsNothing);
      expect(find.text('Incoming statement'), findsOneWidget);
      expect(find.text('Rp 1.250.000'), findsOneWidget);
      expect(find.text('Rp 125.000'), findsOneWidget);
      final status = due.isBefore(DateUtils.dateOnly(now)) ? 'Overdue' : 'Due';
      expect(
        find.text('$status ${DateFormat.MMMd('en').format(due)}'),
        findsOneWidget,
      );
      expect(find.text('1 active'), findsOneWidget);
      expect(find.text('Tokopedia Electronics'), findsOneWidget);
      expect(find.text('Rp 1.350.000'), findsOneWidget);
      expect(find.text('1 of 4 posted · Next Rp 450.000'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is LinearProgressIndicator && widget.value == 0.25,
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Tokopedia Electronics'));
      await tester.tap(find.text('Tokopedia Electronics'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      expect(find.text('Card installment'), findsOneWidget);
      expect(find.text('Rp 1.800.000'), findsOneWidget);
      expect(find.text('1 of 4'), findsOneWidget);
      await tester.drag(find.text('Card installment'), const Offset(-280, 0));
      await tester.pumpAndSettle();
      expect(find.text('Payment history'), findsOneWidget);
      expect(find.text('Tokopedia Electronics 1/4'), findsOneWidget);
      expect(find.text('Tokopedia Electronics 2/4'), findsNothing);
      await tester.tap(find.text('Tokopedia Electronics 1/4'));
      await tester.pumpAndSettle();
      expect(find.text('Linked plan'), findsOneWidget);
      await tester.tap(find.text('Done').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pay bill'));
      await tester.tap(find.text('Pay bill'));
      await tester.pumpAndSettle();
      expect(find.text('Pay credit card'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Visa'), findsOneWidget);
      expect(
        tester
            .widget<NumberInputBox>(find.byType(NumberInputBox))
            .controller
            .displayText,
        '1.250.000',
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => db.transactionsDao.addTransfer(
          fromWalletId: cash,
          toWalletId: card,
          amountMinor: 1250000,
          occurredAt: now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No payment due'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Pay bill'))
            .onPressed,
        isNull,
      );
      expect(find.text('1 active'), findsOneWidget);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('See all'), findsOneWidget);
      await tester.drag(
        find.widgetWithText(WalletCard, 'Visa').hitTestable(),
        const Offset(-110, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Debt'), findsNothing);
      expect(find.text('History'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
