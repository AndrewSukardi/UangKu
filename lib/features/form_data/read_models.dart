import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/core/database/app_database.dart';

extension TransactionDisplay on TransactionListItem {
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
        currency: toWallet?.currency ?? wallet.currency,
      );
    }
    final total =
        tx.amountMinor + (tx.type == TxType.transfer ? tx.feeMinor : 0);
    return (
      minor: incoming == false ? -total : total,
      currency: wallet.currency,
    );
  }
}

extension TransactionTitle on TransactionListItem {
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
      tr('{0} to {1}', [wallet.name, toWallet?.name ?? tr('Unknown wallet')]);

  bool get _isCashAdvance =>
      tx.type == TxType.transfer && wallet.type == WalletType.creditCard;

  /// [viewingWalletId] = the wallet whose page is open (null on global lists).
  String titleFor({int? viewingWalletId}) {
    if (tx.type == TxType.transfer) {
      final from = wallet.name;
      final to = toWallet?.name ?? tr('Unknown');

      if (_isCashAdvance) return tr('Cash advance: {0} → {1}', [from, to]);
      if (viewingWalletId != null && viewingWalletId == tx.walletId) {
        return tr('Transfer to {0}', [to]);
      }
      if (viewingWalletId != null && viewingWalletId == tx.toWalletId) {
        return tr('Transfer from {0}', [from]);
      }
      return '$from → $to'; // global list: BCA → Cash
    }

    final n = tx.note?.trim();
    if (n != null && n.isNotEmpty) return n;

    return category?.displayName ??
        (tx.type == TxType.income ? tr('Income') : tr('Expense'));
  }

  String get title => titleFor();

  String get subtitle {
    if (tx.type != TxType.transfer) return wallet.name;
    final d = tx.description?.trim();
    if (d != null && d.isNotEmpty) return d;
    return _isCashAdvance ? tr('Cash advance') : tr('Transfer');
  }
}
