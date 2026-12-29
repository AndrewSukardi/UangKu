import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/core/database/app_database.dart';

extension TransactionDisplay on TransactionDetails<Wallet?> {
  String get sourceCurrency => wallet?.currency ?? plan!.currency;
  String get walletName => wallet?.name ?? tr('No wallet');

  // For transfers across a selection, use the selected side's currency and
  // direction. A transfer between two selected wallets has no direction.
  int? viewingWalletFor(Set<int> walletIds) {
    if (walletIds.isEmpty || tx.type != TxType.transfer) return null;
    final source = walletIds.contains(tx.walletId);
    final destination = walletIds.contains(tx.toWalletId);
    if (source == destination) return null;
    return source ? tx.walletId : tx.toWalletId;
  }

  /// A transfer between two wallets has no single direction in the global list.
  bool? incomingFor(int? walletId) => switch (tx.type) {
    TxType.income => true,
    TxType.expense => false,
    TxType.transfer => walletId == null ? null : tx.toWalletId == walletId,
  };

  ({int minor, String currency}) amountFor(int? walletId) {
    final incoming = incomingFor(walletId);
    if (incoming == true && tx.type == TxType.transfer) {
      return (
        minor: tx.toAmountMinor ?? tx.amountMinor,
        currency: toWallet?.currency ?? sourceCurrency,
      );
    }
    final total =
        tx.amountMinor + (tx.type == TxType.transfer ? tx.feeMinor : 0);
    return (
      minor: incoming == false ? -total : total,
      currency: sourceCurrency,
    );
  }
}

extension TransactionTitle on TransactionDetails<Wallet?> {
  String get historyTitle {
    if (displayLoanTitle case final title?) return title;
    final note = tx.note?.trim();
    if (note != null && note.isNotEmpty) return note;
    return category?.displayName ??
        switch (tx.type) {
          TxType.income => tr('Income'),
          TxType.expense => tr('Expense'),
          TxType.transfer => tr('Transfer'),
        };
  }

  String get transferTitle =>
      tr('{0} to {1}', [walletName, toWallet?.name ?? tr('Unknown wallet')]);
}
