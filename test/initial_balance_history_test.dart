import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/features/wallet/wallet_page.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/history_tile.dart';
import 'package:UangKu/widgets/initial_balance_row.dart';

void main() {
  setUp(() => initializeDateFormatting('en'));

  testWidgets(
    'wallet and See all preserve the original balance after adjustments',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 950);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = (await tester.runAsync(() async {
        final id = await db.walletsDao.addWallet(
          name: 'Travel',
          type: WalletType.cash,
          currency: 'USD',
          initialBalanceMinor: 12345,
        );
        final wallet = (await db.walletsDao.getWallet(id))!;
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: id,
          amountMinor: 345,
          occurredAt: DateTime.parse(wallet.createdAt).toLocal(),
          note: 'Snack',
        );
        await db.walletsDao.reconcileBalance(id, 11000);
        await db.walletsDao.reconcileBalance(id, 12500);
        await db.walletsDao.addWallet(
          name: 'Other',
          type: WalletType.cash,
          currency: 'IDR',
          initialBalanceMinor: 900,
        );
        return wallet;
      }))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: AppTheme.light, home: const WalletPage()),
        ),
      );
      await tester.pumpAndSettle();

      final opening = find.byType(InitialBalanceRow);
      final tile = find.descendant(
        of: opening,
        matching: find.byType(HistoryTile),
      );
      void checkOpening() {
        expect(find.text('Initial balance'), findsOneWidget);
        expect(
          tester.widget<HistoryTile>(tile).date,
          DateTime.parse(wallet.createdAt).toLocal(),
        );
        expect(tester.widget<HistoryTile>(tile).amount, r'+ $ 123,45');
        expect(
          find.descendant(of: opening, matching: find.text('Travel')),
          findsOneWidget,
        );
      }

      checkOpening();
      expect(find.text('Balance adjustment'), findsNWidgets(2));
      expect(
        tester.getCenter(opening).dy,
        greaterThan(tester.getCenter(find.text('Snack')).dy),
      );

      for (final label in ['Money in', 'Money out', 'All']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        final tab = find.widgetWithText(FilterPill, label);
        expect(tester.widget<FilterPill>(tab).selected, isTrue);
        expect(
          find.descendant(of: tab, matching: find.byType(Icon)),
          findsNothing,
        );
        expect(opening, label == 'All' ? findsOneWidget : findsNothing);
      }
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      checkOpening();
      expect(
        tester
            .widget<TransactionSummary>(find.byType(TransactionSummary))
            .entries,
        hasLength(1),
      );
      expect(
        (await db.walletsDao.getWalletBalance(wallet.id))!.balanceMinor,
        12500,
      );
      expect(await db.select(db.transactions).get(), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('history shows nonzero openings even without transactions', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final empty = await db.walletsDao.addWallet(
        name: 'Empty',
        type: WalletType.cash,
        currency: 'IDR',
      );
      await db.walletsDao.reconcileBalance(empty, 500);
      await db.walletsDao.addWallet(
        name: 'Reserve',
        type: WalletType.cash,
        currency: 'IDR',
        initialBalanceMinor: 50000,
      );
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
    expect(find.text('Initial balance'), findsOneWidget);
    expect(find.text('+ Rp 50.000'), findsOneWidget);
    expect(find.text('No transactions yet.'), findsNothing);
    expect(
      tester
          .widget<TransactionSummary>(find.byType(TransactionSummary))
          .entries,
      isEmpty,
    );
    final opening = tester
        .widget<InitialBalanceRow>(find.byType(InitialBalanceRow))
        .opening;
    final day = DateUtils.dateOnly(opening.time);
    final next = DateUtils.addDaysToDate(day, 1);
    expect(
      ChartHistoryFilter(
        dates: DateTimeRange(start: day, end: day),
      ).includesOpening(opening),
      isTrue,
    );
    expect(
      ChartHistoryFilter(
        dates: DateTimeRange(start: next, end: next),
      ).includesOpening(opening),
      isFalse,
    );
    expect(
      ChartHistoryFilter(type: TxType.income).includesOpening(opening),
      isFalse,
    );
    expect(
      ChartHistoryFilter(
        walletId: opening.wallet.id + 1,
      ).includesOpening(opening),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
