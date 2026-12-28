// Run explicitly with flutter test --no-pub tool/history_benchmark_test.dart.
// This uses a disposable database. Timings are diagnostic, never pass/fail limits.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/history_day_card.dart';

Future<double> _medianMs(Future<void> Function() action) async {
  await action();
  final samples = <int>[];
  for (var i = 0; i < 5; i++) {
    // Drift retires the previous query stream on the next event loop turn.
    await Future<void>.delayed(Duration.zero);
    final clock = Stopwatch()..start();
    await action();
    samples.add(clock.elapsedMicroseconds);
  }
  samples.sort();
  return samples[2] / 1000;
}

void main() {
  test('measure wallet history preparation with deterministic data', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final wallet = await db.walletsDao.addWallet(
      name: 'Sample cash',
      type: WalletType.cash,
      currency: 'IDR',
    );
    Future<int> changes() async =>
        (await db.customSelect('SELECT total_changes() AS n').getSingle())
            .read<int>('n');
    final before = await changes();
    await db.banksDao.syncBuiltinBanks();
    debugPrint(
      'Unchanged bank sync: ${BankAssets.values.length} built-ins, ${await changes() - before} SQLite changes including triggers',
    );

    var previous = 0;
    for (final count in [1000, 10000]) {
      await db.customInsert(
        """
        WITH RECURSIVE samples(n) AS (
          SELECT ${previous + 1} UNION ALL SELECT n+1 FROM samples WHERE n < $count
        )
        INSERT INTO transactions
          (uuid, type, wallet_id, amount_minor, occurred_at, created_at, updated_at)
        SELECT printf('%032x', n), 'income', $wallet, 10000,
          strftime('%Y-%m-%dT%H:%M:%S', '2024-01-01', '+' || n || ' hours'),
          '2024-01-01T00:00:00Z', '2024-01-01T00:00:00Z' FROM samples
      """,
        updates: {db.transactions},
      );
      previous = count;
      Future<List<TransactionListItem>> load([int? limit]) => db.transactionsDao
          .watchTransactions(walletId: wallet, limit: limit)
          .first;
      await Future<void>.delayed(Duration.zero);
      final entries = await load();
      expect(entries, hasLength(count));
      expect(
        (await load(50)).map((e) => e.tx.id),
        entries.take(50).map((e) => e.tx.id),
      );
      final all = await _medianMs(() async {
        expect((await load()).length, count);
      });
      final page = await _medianMs(() async {
        expect((await load(50)).length, 50);
      });
      final group = await _medianMs(() async {
        final days = groupHistoryRows([
          for (final item in entries)
            (
              time: item.tx.occurredAtDate,
              build: () => SizedBox(key: ValueKey(item.tx.id)),
            ),
        ]);
        if (days.isEmpty) fail('Missing grouped transactions');
      });
      debugPrint(
        '$count rows, median ms: full feed $all, first 50 $page, group all $group',
      );
    }
  });
}
