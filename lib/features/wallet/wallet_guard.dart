import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/wallet_funds.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

/// [write] must contain only database work. A declined action leaves the draft
/// open. After explicit approval the transaction runs again with fresh balances.
Future<bool> runWalletAction(
  BuildContext context,
  AppDatabase db,
  Set<int>? walletIds,
  Future<void> Function() write, {
  bool warnEmergency = true,
}) async {
  final approved = <int>{};
  while (context.mounted) {
    try {
      await db.checkedWalletWrite(
        walletIds,
        write,
        approvedEmergency: warnEmergency ? approved : null,
      );
      return true;
    } on WalletWarningException catch (issue) {
      final wallet = issue.wallet;
      final currency = await (db.select(
        db.currencies,
      )..where((row) => row.code.equals(wallet.currency))).getSingle();
      final amount = formatMoney(
        issue.amountMinor,
        currency.minorUnit,
        currency.symbol,
      );
      if (!context.mounted) return false;
      final emergency = issue.reason == WalletWarning.emergency;
      final credit = issue.reason == WalletWarning.creditLimit;
      final canAddIncome = !credit && !wallet.isArchived;
      final accepted = await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.sheet(context),
        builder: (context) => AlertDialog(
          scrollable: true,
          icon: Icon(
            emergency
                ? PhosphorIconsRegular.shieldCheck
                : PhosphorIconsRegular.warningCircle,
          ),
          title: Text(switch (issue.reason) {
            WalletWarning.insufficient => context.tr('Insufficient funds'),
            WalletWarning.creditLimit => context.tr('Credit limit exceeded'),
            WalletWarning.emergency => context.tr('Use emergency funds?'),
          }),
          content: Text(switch (issue.reason) {
            WalletWarning.insufficient =>
              canAddIncome
                  ? context.tr(
                      '“{0}” is short by {1}. Add income to this wallet?',
                      [wallet.name, amount],
                    )
                  : context.tr('“{0}” is short by {1}.', [wallet.name, amount]),
            WalletWarning.creditLimit => context.tr(
              'This would exceed the credit limit on “{0}” by {1}.',
              [wallet.name, amount],
            ),
            WalletWarning.emergency => context.tr(
              'This will take {0} from your emergency fund “{1}”.',
              [amount, wallet.name],
            ),
          }),
          actions: [
            if (emergency || canAddIncome)
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.tr('Cancel')),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                emergency
                    ? context.tr('Use funds')
                    : canAddIncome
                    ? context.tr('Add income')
                    : context.tr('OK'),
              ),
            ),
          ],
        ),
      );
      if (!context.mounted || accepted != true) return false;
      if (emergency) {
        approved.add(wallet.id);
        continue;
      }
      if (canAddIncome) {
        await TransactionPage.open(
          context,
          type: TxType.income,
          wallet: wallet,
        );
      }
      return false;
    }
  }
  return false;
}
