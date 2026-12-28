import 'package:drift/drift.dart';

import 'app_database.dart';
import 'card_billing.dart';

enum WalletWarning { insufficient, creditLimit, emergency }

class WalletWarningException implements Exception {
  const WalletWarningException(this.reason, this.wallet, this.amountMinor);
  final WalletWarning reason;
  final Wallet wallet;
  // The shortage for blocked writes, or the amount leaving an emergency fund.
  final int amountMinor;
}

typedef _Funds = ({int ledger, int current});

extension WalletFunds on AppDatabase {
  // Inspect both the full ledger and the card's current billing cycle. Future
  // payments cannot finance a purchase today, and future charges count too.
  Future<Map<int, _Funds>> _funds(Set<int>? ids, String today) async {
    if (ids != null && ids.isEmpty) return {};
    final filter = ids == null
        ? ''
        : 'WHERE b.wallet_id IN (${List.filled(ids.length, '?').join(',')})';
    final rows = await customSelect(
      'SELECT b.wallet_id, b.balance_minor, b.statement_balance, b.unbilled, '
      'b.reserved, w.credit_limit_minor, '
      'coalesce((SELECT sum(p.principal_minor) FROM ($pendingCardInstallments) p '
      'WHERE p.wallet_id = b.wallet_id), 0) AS all_reserved '
      'FROM ($walletBillingSql) b JOIN wallets w ON w.id = b.wallet_id $filter',
      variables: [
        Variable.withString(today),
        if (ids != null)
          for (final id in ids) Variable.withInt(id),
      ],
    ).get();
    final result = <int, _Funds>{};
    for (final row in rows) {
      final statement = row.readNullable<int>('statement_balance');
      final limit = statement == null
          ? 0
          : row.readNullable<int>('credit_limit_minor');
      // Older cards without a configured limit have no known ceiling.
      if (limit == null) continue;
      final ledger =
          row.read<int>('balance_minor') -
          row.read<int>('all_reserved') +
          limit;
      result[row.read<int>('wallet_id')] = (
        ledger: ledger,
        current: statement == null
            ? ledger
            : statement -
                  row.read<int>('unbilled') -
                  row.read<int>('reserved') +
                  limit,
      );
    }
    return result;
  }

  /// A single transaction checks the actual impact, including transfers, fees,
  /// installment reservations and reversals of the original entry during edits.
  /// Existing deficits may stay unchanged or improve. A warning rolls back all
  /// linked writes before control returns to the UI.
  Future<T> checkedWalletWrite<T>(
    Set<int>? walletIds,
    Future<T> Function() write, {
    Set<int>? approvedEmergency,
  }) => transaction(() async {
    final today = toDbLocal(DateTime.now()).substring(0, 10);
    final before = await _funds(walletIds, today);
    final value = await write();
    final after = await _funds(walletIds, today);
    WalletWarningException? warning;
    for (final MapEntry(key: id, value: old) in before.entries) {
      final next = after[id];
      if (next == null) continue;
      final ledgerDebit = next.ledger < old.ledger;
      final currentDebit = next.current < old.current;
      if (!ledgerDebit && !currentDebit) continue;
      final wallet = await walletsDao.getWallet(id);
      if (wallet == null) continue;
      if ((ledgerDebit && next.ledger < 0) ||
          (currentDebit && next.current < 0)) {
        throw WalletWarningException(
          wallet.type == WalletType.creditCard
              ? WalletWarning.creditLimit
              : WalletWarning.insufficient,
          wallet,
          -(currentDebit && next.current < 0 ? next.current : next.ledger),
        );
      }
      if (wallet.isEmergency &&
          approvedEmergency != null &&
          !approvedEmergency.contains(id)) {
        warning ??= WalletWarningException(
          WalletWarning.emergency,
          wallet,
          old.ledger - next.ledger,
        );
      }
    }
    if (warning != null) throw warning;
    return value;
  });
}
