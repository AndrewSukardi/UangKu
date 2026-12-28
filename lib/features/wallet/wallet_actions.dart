import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/wallet.dart' as form;
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/number_pad.dart';

enum _WalletAction {
  edit('Edit', PhosphorIconsRegular.pencilSimple),
  reconcile('Adjust', PhosphorIconsRegular.slidersHorizontal),
  payment('Payment', PhosphorIconsRegular.handCoins),
  archive('Archive', PhosphorIconsRegular.archive),
  delete('Delete', PhosphorIconsRegular.trash);

  const _WalletAction(this._label, this.icon);
  final String _label;
  String get label => tr(_label);
  final IconData icon;
}

class WalletActions extends ConsumerWidget {
  const WalletActions({
    super.key,
    required this.item,
    required this.currency,
    required this.balance,
    required this.paymentDueMinor,
    required this.hasTransactions,
  });

  final WalletWithIcon item;
  final Currency currency;
  final int balance;
  final int paymentDueMinor;
  final bool hasTransactions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final action in [
        _WalletAction.edit,
        item.wallet.type == WalletType.creditCard
            ? _WalletAction.payment
            : _WalletAction.reconcile,
        _WalletAction.archive,
        _WalletAction.delete,
      ])
        Expanded(
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: switch (action) {
                _WalletAction.delete => context.extra.error.onContainer,
                _WalletAction.payment => context.extra.primaryAction,
                _ => context.colors.onSurface,
              },
              disabledForegroundColor: context.extra.disabledForeground,
              minimumSize: const Size(0, AppDimensions.touchTarget),
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space4,
              ),
              textStyle: context.text.labelSmall,
            ),
            onPressed: action == _WalletAction.payment && paymentDueMinor == 0
                ? null
                : () => _run(context, ref, action),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(action.icon, size: AppDimensions.iconSize),
                Text(
                  action.label,
                  textAlign: TextAlign.center,
                  semanticsLabel: action == _WalletAction.reconcile
                      ? context.tr('Adjust balance')
                      : null,
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    _WalletAction action,
  ) async {
    final dao = ref.read(walletsDaoProvider);
    final snackBar = AppSnackBarHost.maybeOf(context);
    final wallet = item.wallet;
    try {
      switch (action) {
        case _WalletAction.edit:
          await form.WalletPage.edit(context, item);
        case _WalletAction.payment:
          await TransactionPage.openCardPayment(
            context,
            card: wallet,
            currency: currency,
            paymentDueMinor: paymentDueMinor,
          );
        case _WalletAction.archive:
          if (!await _confirmWalletAction(context, action, wallet.name)) return;
          await dao.setArchived(wallet.id, true);
          snackBar?.show(tr('Wallet archived.'));
        case _WalletAction.delete:
          if (hasTransactions) {
            snackBar?.show(
              context.tr(
                'This wallet has transactions. Archive it to keep its history.',
              ),
              error: true,
            );
            return;
          }
          if (!await confirmWalletDeletion(context, wallet.name)) return;
          await dao.deleteWallet(wallet.id);
          snackBar?.show(tr('Wallet deleted.'));
        case _WalletAction.reconcile:
          final target = await showDialog<int>(
            context: context,
            animationStyle: AppMotion.sheet(context),
            builder: (_) =>
                _ReconcileBalanceDialog(currency: currency, balance: balance),
          );
          if (target == null || !context.mounted) return;
          final saved = await runWalletAction(
            context,
            dao.attachedDatabase,
            {wallet.id},
            () => dao.reconcileBalance(wallet.id, target),
            warnEmergency: false,
          );
          if (!saved) return;
          snackBar?.show(tr('Balance reconciled.'));
      }
    } catch (_) {
      snackBar?.show(switch (action) {
        _WalletAction.edit => tr('Could not open wallet settings.'),
        _WalletAction.payment => tr('Could not open payment.'),
        _WalletAction.archive => tr('Could not archive the wallet.'),
        _WalletAction.delete => tr('Could not delete the wallet.'),
        _WalletAction.reconcile => tr('Could not reconcile the balance.'),
      }, error: true);
    }
  }
}

Future<bool> confirmWalletDeletion(BuildContext context, String name) =>
    _confirmWalletAction(context, _WalletAction.delete, name);

Future<bool> _confirmWalletAction(
  BuildContext context,
  _WalletAction action,
  String name,
) async {
  final deleting = action == _WalletAction.delete;
  return await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.sheet(context),
        builder: (context) => AlertDialog(
          title: Text(context.tr('{0} wallet?', [action.label])),
          content: Text(
            deleting
                ? context.tr('“{0}” will be permanently deleted.', [name])
                : context.tr(
                    '“{0}” will be hidden from the wallet list. Its transaction history will be kept.',
                    [name],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              style: deleting
                  ? AppTheme.destructiveConfirmation(context)
                  : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action.label),
            ),
          ],
        ),
      ) ??
      false;
}

class _ReconcileBalanceDialog extends StatefulWidget {
  const _ReconcileBalanceDialog({
    required this.currency,
    required this.balance,
  });
  final Currency currency;
  final int balance;

  @override
  State<_ReconcileBalanceDialog> createState() =>
      _ReconcileBalanceDialogState();
}

class _ReconcileBalanceDialogState extends State<_ReconcileBalanceDialog> {
  Currency get _currency => widget.currency;
  late final _amount = TextEditingController(
    text: formatMinorAmount(
      widget.balance,
      _currency.minorUnit,
      grouping: false,
    ),
  );
  late final _pad = DecimalAmountPadController(
    _amount,
    () => _currency.minorUnit,
    allowNegative: true,
    maxDigits: 19,
  );

  @override
  void initState() {
    super.initState();
    _pad.open();
  }

  int? _parseAmount(String text) {
    final value = RegExp(r'^(-?)(\d+)(?:,(\d*))?$').firstMatch(text.trim());
    if (value == null) return null;
    final fraction = value[3] ?? '';
    if (fraction.length > _currency.minorUnit) return null;
    return int.tryParse(
      '${value[1]}${value[2]}${fraction.padRight(_currency.minorUnit, '0')}',
    );
  }

  @override
  void dispose() {
    _pad.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = formatMoney(
      widget.balance,
      _currency.minorUnit,
      _currency.symbol,
    );
    return ListenableBuilder(
      listenable: _pad,
      builder: (context, _) {
        final target = _parseAmount(_amount.text);
        final keypad = NumberPad.docked(
          context,
          _pad,
          zeroShortcut: _currency.zeroShortcut,
        );
        return Column(
          children: [
            Expanded(
              child: AlertDialog(
                title: Text(context.tr('Reconcile balance')),
                scrollable: true,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space24,
                  vertical: AppDimensions.space16,
                ),
                content: SizedBox(
                  width: 320,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDimensions.space16,
                    children: [
                      MoneyText(
                        context.tr('Current balance: {0}', [current]),
                        symbol: _currency.symbol,
                      ),
                      AppField.number(
                        label: context.tr('Actual balance ({0})', [
                          _currency.code,
                        ]),
                        isRequired: true,
                        amountPad: _pad,
                        prefixText: '${_currency.symbol} ',
                      ),
                      if (target == null && _amount.text.length > 1)
                        Text(
                          context.tr('Enter a valid balance'),
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.error,
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('Cancel')),
                  ),
                  FilledButton(
                    onPressed: target == null || target == widget.balance
                        ? null
                        : () => Navigator.pop(context, target),
                    child: Text(context.tr('Reconcile')),
                  ),
                ],
              ),
            ),
            NumberPadDock(
              child: keypad == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.all(AppDimensions.space8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: keypad,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
