import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/widgets/history_day_card.dart';

void main() {
  test('day groups preserve tie order, with or without a late opening row', () {
    HistoryRow row(int day, int id) => (
      time: DateTime(2026, 2, day, 10),
      build: () => SizedBox(key: ValueKey(id)),
    );
    final a = row(2, 1), b = row(2, 2), c = row(1, 3);
    for (final rows in [
      [a, b, c],
      [a, c, b],
    ]) {
      final original = rows.toList();
      final groups = groupHistoryRows(rows);
      expect(groups.keys, [DateTime(2026, 2, 2), DateTime(2026, 2)]);
      expect(groups.values.first, [a, b]);
      expect(groups.values.last, [c]);
      expect(rows, original);
    }
    expect(groupHistoryRows([]), isEmpty);
  });

  test(
    'bank sync skips unchanged rows and repairs only catalog fields',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final original = (await db.select(db.banks).get()).singleWhere(
        (b) => b.code == 'bca',
      );
      Future<int> changes() async =>
          (await db.customSelect('SELECT total_changes() AS n').getSingle())
              .read<int>('n');
      final before = await changes();
      await db.banksDao.syncBuiltinBanks();
      expect(await changes(), before);
      await db.customStatement(
        "UPDATE banks SET short_name = NULL, is_archived = 1 WHERE code = 'bca'",
      );
      await db.banksDao.syncBuiltinBanks();
      final repaired = (await db.banksDao.getBank(original.id))!;
      expect(repaired.shortName, original.shortName);
      expect(repaired.isArchived, isTrue);
      expect(repaired.uuid, original.uuid);
    },
  );

  test(
    'full history matches joined rows and refreshes related records',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final dao = db.transactionsDao;
      final local = await db.walletsDao.addWallet(
        name: 'Cash',
        type: WalletType.cash,
        currency: 'IDR',
        initialBalanceMinor: 1000000,
      );
      final foreign = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.cash,
        currency: 'USD',
      );
      final category = (await db.select(db.categories).get()).firstWhere(
        (c) => c.type == CategoryType.expense,
      );
      final day = DateTime(2026, 2, 5);
      await dao.addEntry(
        type: TxType.expense,
        walletId: local,
        amountMinor: 1000,
        occurredAt: day,
        categoryId: category.id,
      );
      await dao.addTransfer(
        fromWalletId: local,
        toWalletId: foreign,
        amountMinor: 16000,
        toAmountMinor: 100,
        feeMinor: 500,
        occurredAt: day,
      );
      await db.assetPurchasesDao.savePurchase(
        name: 'Chair',
        currency: 'IDR',
        amountMinor: 25000,
        purchasedOn: day,
        walletId: local,
      );
      await db.assetPurchasesDao.savePurchase(
        name: 'Desk',
        currency: 'IDR',
        amountMinor: 50000,
        purchasedOn: day,
      );
      expect(await db.assetPurchasesDao.watchPurchaseCount().first, 2);
      // Analytics keeps the rate stream active alongside transaction history.
      final rates = StreamIterator(db.watchRates());
      addTearDown(rates.cancel);
      expect(await rates.moveNext(), isTrue);
      Record data(TransactionListItem e) => (
        e.tx,
        e.wallet,
        e.toWallet,
        e.category,
        e.categoryIcon,
        e.plan,
        e.assetPurchase,
      );
      for (final wallet in [null, local, foreign]) {
        final full = await dao.watchTransactions(walletId: wallet).first;
        final joined = await dao
            .watchTransactions(walletId: wallet, limit: 50)
            .first;
        expect(full.map(data), joined.map(data));
        if (wallet == null) {
          expect(full, hasLength(3));
          expect(full.first.wallet, same(full.last.wallet));
          expect(full.first.assetPurchase?.name, 'Chair');
        }
      }
      final stream = StreamIterator(
        dao.watchTransactions(categoryId: category.id),
      );
      addTearDown(stream.cancel);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.single.wallet.name, 'Cash');
      await db.customUpdate(
        "UPDATE wallets SET name = 'New cash' WHERE id = $local",
        updates: {db.wallets},
      );
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.single.wallet.name, 'New cash');
    },
  );

  test(
    'chart keeps range order, currencies, empty periods and exclusive ends',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final dao = db.transactionsDao;
      final local = await db.walletsDao.addWallet(
        name: 'Cash',
        type: WalletType.cash,
        currency: 'IDR',
        initialBalanceMinor: 1000000,
      );
      final foreign = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.cash,
        currency: 'USD',
      );
      final jan = DateTime(2026),
          feb = DateTime(2026, 2),
          mar = DateTime(2026, 3);
      await dao.addEntry(
        type: TxType.income,
        walletId: local,
        amountMinor: 80000,
        occurredAt: jan,
      );
      await dao.addEntry(
        type: TxType.expense,
        walletId: local,
        amountMinor: 9000,
        occurredAt: feb,
      );
      await dao.addEntry(
        type: TxType.income,
        walletId: foreign,
        amountMinor: 600,
        occurredAt: feb,
      );
      await dao.addTransfer(
        fromWalletId: local,
        toWalletId: foreign,
        amountMinor: 16000,
        toAmountMinor: 100,
        feeMinor: 500,
        occurredAt: feb,
      );
      final totals = await dao.watchSummaries([
        (start: feb, end: mar),
        (start: mar, end: DateTime(2026, 4)),
        (start: jan, end: feb),
        (start: jan, end: mar),
      ]).first;
      expect(
        [
          for (final bucket in totals)
            [
              for (final s in bucket)
                (s.currency, s.incomeMinor, s.expenseMinor),
            ],
        ],
        [
          [('IDR', 0, 9000), ('USD', 600, 0)],
          [],
          [('IDR', 80000, 0)],
          [('IDR', 80000, 9000), ('USD', 600, 0)],
        ],
      );
    },
  );
}
