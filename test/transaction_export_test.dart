import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/services/export/statement.dart';
import 'package:UangKu/services/export/statement_pdf.dart';
import 'package:UangKu/services/export/transaction_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late int bank, travel;
  final start = DateTime(2026, 12);
  final end = DateTime(2026, 12, 27);
  Future<int> wallet(
    String name, {
    String currency = 'IDR',
    int initial = 0,
  }) async {
    final id = await db.walletsDao.addWallet(
      name: name,
      type: WalletType.cash,
      currency: currency,
      initialBalanceMinor: initial,
    );
    await db.walletsDao.updateWallet(
      id,
      const WalletsCompanion(createdAt: Value('2026-01-01T00:00:00Z')),
    );
    return id;
  }

  Future<TransactionExport> load(
    Set<int> ids, [
    ExportFormat format = ExportFormat.pdf,
  ]) => TransactionExport.load(
    db,
    from: start,
    through: end,
    walletIds: ids,
    format: format,
  );
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    bank = await wallet('BCA Main', initial: 18450000);
    travel = await wallet('SGD Travel', currency: 'SGD', initial: 42000);
    await db.transactionsDao.addEntry(
      type: TxType.income,
      walletId: bank,
      amountMinor: 200000,
      occurredAt: DateTime(2026, 11, 30, 23, 59, 59),
    );
    await db.transactionsDao.addTransfer(
      fromWalletId: bank,
      toWalletId: travel,
      amountMinor: 120000,
      feeMinor: 1000,
      toAmountMinor: 1000,
      occurredAt: start,
    );
    await db.transactionsDao.addEntry(
      type: TxType.expense,
      walletId: travel,
      amountMinor: 1250,
      occurredAt: DateTime(2026, 12, 27, 23, 59, 59),
      note: 'Airport café',
      description: 'Terminal 3',
    );
    await db.transactionsDao.addEntry(
      type: TxType.expense,
      walletId: bank,
      amountMinor: 30000,
      occurredAt: DateTime(2026, 12, 28),
    );
  });
  tearDown(() => db.close());

  test(
    'CSV keeps transaction details and both transfer wallets with inclusive dates',
    () async {
      await db.transactionsDao.addEntry(
        type: TxType.expense,
        walletId: travel,
        amountMinor: 400,
        occurredAt: end,
        description: '=1,"2"\nline',
      );
      final data = await load({travel}, ExportFormat.csv);
      final text = utf8.decode(data.csv());
      expect(text, contains('expense,"SGD Travel",SGD,12.50,0.00'));
      expect(
        text,
        contains('transfer,"BCA Main",IDR,120000,1000,"SGD Travel",SGD,10.00'),
      );
      expect(text, contains('''"'=1,""2""\nline"'''));
      expect(text, isNot(contains('balance')));
      expect(data.transactions, hasLength(3));
      expect(
        data.filename(ExportFormat.csv, end),
        endsWith('20261227000000.csv'),
      );
      expect((await load({bank}, ExportFormat.csv)).transactions, hasLength(1));
    },
  );

  test(
    'prior balances, exchange rate history, transfer legs and fees',
    () async {
      final awaited = await load({travel, bank});
      expect(
        () => Statement(awaited, 'IDR'),
        throwsA(isA<MissingStatementRate>()),
      );
      await db.saveRate('SGD', 'IDR', '12000', effectiveAt: start);
      await db.saveRate('SGD', 'IDR', '13000', effectiveAt: end);
      final statement = Statement(await load({travel, bank}), 'IDR');
      expect(statement.opening, BigInt.from(18650000 + 420 * 12000));
      expect(statement.expenses, BigInt.from(1000 + 162500));
      expect(statement.income, BigInt.zero);
      expect(
        statement.rows.first.balance,
        statement.opening - BigInt.from(1000),
      );
      expect(statement.closing, BigInt.from(18529000 + 41750 * 130));
      expect(statement.rows.last.balance, statement.closing);
      final onlyTravel = Statement(await load({travel}), 'IDR');
      expect(onlyTravel.base.code, 'SGD');
      expect(onlyTravel.rows.first.amount, BigInt.from(1000));
      expect(onlyTravel.closing, BigInt.from(41750));
      expect(onlyTravel.expenses, BigInt.from(1250));
      expect(
        Statement(await load({bank}), 'IDR').closing,
        BigInt.from(18529000),
      );
    },
  );

  test(
    'initial balance and adjustments stay out of income and expenses',
    () async {
      final id = await db.walletsDao.addWallet(
        name: 'New',
        type: WalletType.cash,
        currency: 'IDR',
        initialBalanceMinor: 200,
      );
      await db.walletsDao.reconcileBalance(id, 300);
      final now = DateTime.now();
      final data = await TransactionExport.load(
        db,
        from: DateTime(now.year - 1),
        through: DateTime(now.year + 1),
        walletIds: {id},
        format: ExportFormat.pdf,
      );
      final statement = Statement(data, 'IDR');
      expect(statement.rows.map((r) => r.title), [
        'Initial balance',
        'Balance adjustment',
      ]);
      expect(statement.opening, BigInt.zero);
      expect(statement.closing, BigInt.from(300));
      expect(statement.income, BigInt.zero);
      expect(statement.expenses, BigInt.zero);
    },
  );

  test(
    'branded PDF runs off the UI isolate and paginates transactions and wallets',
    () async {
      await db.saveRate('SGD', 'IDR', '12000', effectiveAt: start);
      final cash = await wallet('Cash', initial: 1249000);
      final goPay = await wallet('GoPay', initial: 1680500);
      final ids = {
        bank,
        travel,
        goPay,
        cash,
        await wallet('Savings', initial: 2500000),
      };
      const purchases = [
        ('Kopi Kenangan – Grand Indonesia', 'Morning coffee', 48000),
        ('Grand Lucky Superstore', 'Weekly groceries', 642500),
        ('Airport train', 'Round trip', 150000),
        ('Apartment utilities', 'Electricity and water', 320000),
      ];
      final categories = (await db.select(db.categories).get())
          .where((c) => c.type == CategoryType.expense)
          .toList();
      for (var i = 1; i <= 24; i++) {
        final purchase = purchases[i % 4];
        await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: [goPay, bank, cash, bank][i % 4],
          amountMinor: purchase.$3,
          occurredAt: DateTime(2026, 12, i, 9, 45),
          categoryId: categories[i % 4].id,
          note: purchase.$1,
          description: purchase.$2,
        );
      }
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: bank,
        amountMinor: 12500000,
        occurredAt: DateTime(2026, 12, 25, 14, 2),
        note: 'Monthly salary',
      );
      final data = await load(ids);
      final bytes = await generateStatement(
        data,
        'Nadia Kusuma',
        'IDR',
        DateTime(2026, 12, 28, 10, 42),
      );
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)),
        hasLength(4),
      );
      if (const bool.fromEnvironment('PREVIEW_STATEMENT')) {
        await File('build/statement.pdf').writeAsBytes(bytes);
        await File('build/transactions.csv').writeAsBytes(data.csv());
      }
    },
  );
}
