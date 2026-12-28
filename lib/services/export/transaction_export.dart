import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm, Variable;
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

enum ExportFormat { pdf, csv }

/// One consistent snapshot for the selected local calendar days. No live
/// database objects cross into the isolate that generates the document.
class TransactionExport {
  TransactionExport._(
    this.start,
    this.end,
    this.wallets,
    this.transactions,
    this.units,
    this.rates,
    this.adjustments,
    this.priorActivity,
  );

  final DateTime start, end;
  final Map<int, Wallet> wallets;
  final List<TransactionListItem> transactions;
  final Map<String, Currency> units;
  final RateBook? rates;
  final List<WalletReconciliation> adjustments;
  final Map<int, BigInt> priorActivity;

  static Future<TransactionExport> load(
    AppDatabase db, {
    required DateTime from,
    required DateTime through,
    required Set<int> walletIds,
    required ExportFormat format,
  }) => db.transaction(() async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(through.year, through.month, through.day);
    if (walletIds.isEmpty || end.isBefore(start)) throw ArgumentError();
    final wallets =
        await (db.select(db.wallets)
              ..where((w) => w.id.isIn(walletIds))
              ..orderBy([(w) => OrderingTerm.asc(w.name)]))
            .get();
    if (wallets.length != walletIds.length) {
      throw StateError('Wallet unavailable');
    }
    final rows = await db.transactionsDao.exportTransactions(
      from: start,
      toExclusive: DateTime(end.year, end.month, end.day + 1),
      walletIds: walletIds,
    );
    final pdf = format == ExportFormat.pdf;
    final rates = pdf ? await db.loadRates() : null;
    final units =
        rates?.currencies ??
        {for (final c in await db.select(db.currencies).get()) c.code: c};
    final adjustments = pdf
        ? await (db.select(
            db.walletReconciliations,
          )..where((a) => a.walletId.isIn(walletIds))).get()
        : <WalletReconciliation>[];
    final prior = <int, BigInt>{};
    if (pdf) {
      // Same debit and credit rules as v_wallet_balance, up to (but excluding)
      // the first selected day. Avoid loading earlier transaction details.
      final changes = await db
          .customSelect(
            '''
        SELECT w.id,
          COALESCE((SELECT SUM(CASE WHEN type = 'income' THEN amount_minor
            ELSE -(amount_minor + fee_minor) END) FROM transactions
            WHERE wallet_id = w.id AND occurred_at < ?1), 0) AS outgoing,
          COALESCE((SELECT SUM(COALESCE(to_amount_minor, amount_minor))
            FROM transactions WHERE to_wallet_id = w.id AND occurred_at < ?1), 0) AS incoming
        FROM wallets w WHERE w.id IN (${walletIds.map((_) => '?').join(',')})
      ''',
            variables: [
              Variable.withString(toDbLocal(start)),
              ...walletIds.map(Variable.withInt),
            ],
          )
          .get();
      for (final row in changes) {
        prior[row.read<int>('id')] =
            BigInt.from(row.read<int>('outgoing')) +
            BigInt.from(row.read<int>('incoming'));
      }
    }
    return TransactionExport._(
      start,
      end,
      {for (final w in wallets) w.id: w},
      rows,
      units,
      rates,
      adjustments,
      prior,
    );
  });

  String filename(ExportFormat format, DateTime generated) {
    String date(DateTime d) => toDbLocal(d).substring(0, 10);
    final time = toDbLocal(generated).replaceAll(RegExp(r'[- :]'), '');
    return 'UangKu_${date(start)}_${date(end)}_$time.${format.name}';
  }

  Uint8List csv() {
    // Use exact decimal values and ISO currency codes for spreadsheet import.
    String amount(int value, String code) => formatMinorAmount(
      value,
      units[code]!.minorUnit,
      grouping: false,
    ).replaceAll(',', '.');
    String field(String text) {
      // Spreadsheet programs may evaluate user-entered cells as formulas.
      if (RegExp(r'^[\s\uFEFF]*[=+@-]').hasMatch(text)) text = "'$text";
      return '"${text.replaceAll('"', '""')}"';
    }

    final output = StringBuffer(
      '\uFEFFDate,Time,Type,Wallet,Currency,Amount,Fee,To wallet,To currency,To amount,Category,Note,Description\r\n',
    );
    for (final entry in transactions) {
      final tx = entry.tx;
      final code = entry.wallet.currency;
      final to = entry.toWallet;
      final date = toDbLocal(tx.occurredAtDate);
      output.write(
        [
          date.substring(0, 10),
          date.substring(11),
          tx.type.name,
          field(entry.wallet.name),
          code,
          amount(tx.amountMinor, code),
          amount(tx.feeMinor, code),
          field(to?.name ?? ''),
          to?.currency ?? '',
          if (to != null)
            amount(tx.toAmountMinor ?? tx.amountMinor, to.currency)
          else
            '',
          field(entry.category?.name ?? ''),
          field(tx.note ?? ''),
          field(tx.description ?? ''),
        ].join(','),
      );
      output.write('\r\n');
    }
    return utf8.encode(output.toString());
  }
}
