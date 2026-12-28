import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'transaction_export.dart';

class MissingStatementRate implements Exception {
  const MissingStatementRate(this.from, this.to);
  final String from, to;
}

typedef StatementRow = ({
  DateTime time,
  String title,
  String detail,
  Wallet wallet,
  BigInt amount,
  BigInt converted,
  BigInt balance,
  bool neutral,
});

typedef _Event = ({
  DateTime time,
  int order,
  int id,
  Wallet wallet,
  BigInt amount,
  TransactionListItem? item,
});

class Statement {
  Statement(this.data, String preferred) {
    final codes = data.wallets.values.map((w) => w.currency).toSet();
    // A single-currency selection is useful even without an exchange rate.
    base = data.units[codes.length == 1 ? codes.single : preferred]!;
    final events = <_Event>[];
    final stop = DateTime(data.end.year, data.end.month, data.end.day + 1);
    for (final w in data.wallets.values) {
      balances[w.id] = data.priorActivity[w.id]!;
      final changes = data.adjustments.where((a) => a.walletId == w.id);
      final initial = WalletOpening.from(w, changes);
      void balanceEvent(DateTime time, BigInt amount, int order, int id) {
        if (time.isBefore(data.start)) {
          _apply(w, amount);
        } else if (time.isBefore(stop)) {
          events.add((
            time: time,
            wallet: w,
            amount: amount,
            order: order,
            id: id,
            item: null,
          ));
        }
      }

      if (initial != null) {
        balanceEvent(initial.time, BigInt.from(initial.amountMinor), 0, w.id);
      }
      for (final a in changes) {
        balanceEvent(
          DateTime.parse(a.createdAt).toLocal(),
          BigInt.from(a.balanceAfterMinor) - BigInt.from(a.balanceBeforeMinor),
          2,
          a.id,
        );
      }
    }
    opening = _total(data.start);
    for (final entry in data.transactions) {
      final tx = entry.tx;
      final incoming = !data.wallets.containsKey(tx.walletId);
      final amount = incoming
          ? BigInt.from(tx.toAmountMinor ?? tx.amountMinor)
          : tx.type == TxType.income
          ? BigInt.from(tx.amountMinor)
          : -BigInt.from(tx.amountMinor) - BigInt.from(tx.feeMinor);
      events.add((
        time: tx.occurredAtDate,
        order: 1,
        id: tx.id,
        wallet: incoming ? entry.toWallet! : entry.wallet,
        amount: amount,
        item: entry,
      ));
    }
    events.sort((a, b) {
      final time = a.time.compareTo(b.time);
      if (time != 0) return time;
      return a.order == b.order
          ? a.id.compareTo(b.id)
          : a.order.compareTo(b.order);
    });
    for (final event in events) {
      _post(event);
    }
    closingTime = stop.subtract(const Duration(seconds: 1));
    closing = _total(closingTime);
  }

  final TransactionExport data;
  late final Currency base;
  late final DateTime closingTime;
  late final BigInt opening, closing;
  final balances = <int, BigInt>{};
  final spending = <String, BigInt>{};
  final rows = <StatementRow>[];
  BigInt income = BigInt.zero, expenses = BigInt.zero;
  int incomes = 0, outflows = 0;

  BigInt convert(BigInt value, Wallet wallet, DateTime time) {
    final currency = wallet.currency;
    if (currency == base.code) return value;
    final quote = data.rates!.rate(currency, base.code, at: toDbLocal(time));
    if (quote == null) throw MissingStatementRate(currency, base.code);
    return quote.convert(
      value,
      data.units[currency]!.minorUnit,
      base.minorUnit,
    );
  }

  BigInt _total(DateTime at) => data.wallets.values.fold(
    BigInt.zero,
    (sum, w) => sum + convert(balances[w.id]!, w, at),
  );

  void _apply(Wallet w, BigInt value) =>
      balances[w.id] = balances[w.id]! + value;

  void _post(_Event event) {
    final entry = event.item;
    final w = event.wallet;
    _apply(w, event.amount);
    final converted = convert(event.amount, w, event.time);
    var neutral = false;
    String title, detail;
    if (entry == null) {
      title = event.order == 0 ? 'Initial balance' : 'Balance adjustment';
      detail = 'Wallet balance';
    } else {
      final tx = entry.tx;
      final category = entry.category?.name;
      title = entry.loanTitle ?? tx.note?.trim() ?? '';
      if (title.isEmpty) title = category ?? entry.historyTitle;
      final labels = <String>[];
      if (tx.type == TxType.transfer) {
        final to = entry.toWallet!;
        neutral =
            data.wallets.containsKey(tx.walletId) &&
            data.wallets.containsKey(to.id);
        if (neutral) {
          _apply(to, BigInt.from(tx.toAmountMinor ?? tx.amountMinor));
        }
        labels.add('${entry.wallet.name} to ${to.name}');
        if (tx.feeMinor != 0 && data.wallets.containsKey(tx.walletId)) {
          final fee = convert(BigInt.from(tx.feeMinor), w, event.time);
          _expense('Transfer fees', fee);
          labels.add('Fee included');
        }
      } else if (tx.type == TxType.income) {
        income += converted;
        incomes++;
        labels.add(category ?? 'Income');
      } else {
        _expense(category ?? 'Uncategorized', -converted);
        labels.add(category ?? 'Expense');
      }
      if (tx.description?.trim() case final String description
          when description.isNotEmpty) {
        labels.add(description);
      }
      detail = labels.join(' · ');
    }
    rows.add((
      time: event.time,
      title: title,
      detail: detail,
      wallet: w,
      amount: event.amount,
      converted: converted,
      balance: _total(event.time),
      neutral: neutral,
    ));
  }

  void _expense(String category, BigInt value) {
    expenses += value;
    outflows++;
    spending[category] = (spending[category] ?? BigInt.zero) + value;
  }
}
