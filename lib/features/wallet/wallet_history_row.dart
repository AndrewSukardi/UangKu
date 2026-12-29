import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/assets_page.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/history_tile.dart';
import 'package:UangKu/widgets/history_transaction_row.dart';
import 'package:UangKu/widgets/swipe_action_row.dart';

import 'transaction_preview_dialog.dart';

enum _Action {
  duplicate('Duplicate', PhosphorIconsRegular.copy),
  edit('Edit', PhosphorIconsRegular.pencilSimple),
  delete('Delete', PhosphorIconsRegular.trash);

  const _Action(this._label, this.icon);
  final String _label;
  String get label => tr(_label);
  final IconData icon;

  AppColorPair colors(BuildContext context) => switch (this) {
    duplicate => context.extra.info,
    edit => context.extra.aqua,
    delete => context.extra.error,
  };
}

class WalletReconciliationRow extends StatelessWidget {
  const WalletReconciliationRow({
    super.key,
    required this.entry,
    required this.currency,
  });

  final WalletReconciliation entry;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final before = formatMoney(
      entry.balanceBeforeMinor,
      currency.minorUnit,
      currency.symbol,
    );
    final after = formatMoney(
      entry.balanceAfterMinor,
      currency.minorUnit,
      currency.symbol,
    );
    final change = formatBalanceChange(
      entry.balanceBeforeMinor,
      entry.balanceAfterMinor,
      currency.minorUnit,
      currency.symbol,
    );
    final accent = context.extra.aqua;
    return HistoryTile(
      date: DateTime.parse(entry.createdAt).toLocal(),
      icon: IconBadge(
        size: HistoryTile.iconSize,
        background: accent.container,
        child: Icon(PhosphorIconsRegular.scales, color: accent.onContainer),
      ),
      title: context.tr('Balance adjustment'),
      detail: MoneyText('$before → $after', symbol: currency.symbol),
      amount: change,
      amountColor: context.colors.onSurface,
    );
  }
}

class WalletHistoryRow extends ConsumerStatefulWidget {
  const WalletHistoryRow({
    super.key,
    required this.entry,
    required this.walletId,
    required this.currency,
    required this.currencies,
  });

  final TransactionListItem entry;
  final int walletId;
  final Currency currency;
  final Map<String, Currency> currencies;

  @override
  ConsumerState<WalletHistoryRow> createState() => _WalletHistoryRowState();
}

class _WalletHistoryRowState extends ConsumerState<WalletHistoryRow> {
  bool _busy = false;

  TransactionListItem get entry => widget.entry;
  TransactionEntry get tx => entry.tx;
  bool get _incoming => entry.incomingFor(widget.walletId)!;
  bool get _transfer => tx.type == TxType.transfer;
  String get _transferTitle => entry.transferTitle;

  String get _title {
    if (entry.displayLoanTitle case final title?) return title;
    final title = tx.note?.trim();
    if (title != null && title.isNotEmpty) return title;
    if (_transfer) return _transferTitle;
    return entry.category?.displayName ??
        (tx.type == TxType.income ? tr('Income') : tr('Expense'));
  }

  Future<void> _run(_Action action) async {
    if (_busy) return;
    final dao = ref.read(transactionsDaoProvider);
    final snackBar = AppSnackBarHost.maybeOf(context);
    final id = tx.id;
    _busy = true;
    try {
      if (action == _Action.edit) {
        final source = widget.currencies[entry.wallet.currency];
        final destination = widget.currencies[entry.toWallet?.currency];
        if (source == null || (_transfer && destination == null)) {
          throw StateError(tr('Transaction currency unavailable.'));
        }
        if (entry.assetPurchase case final purchase?) {
          await AssetsPage.openForm(
            context,
            currencies: widget.currencies,
            currency: source,
            item: (purchase: purchase, wallet: entry.wallet),
          );
        } else {
          await TransactionPage.edit(context, entry, source, destination);
        }
        return;
      }
      final confirmed = await _confirm(action);
      if (confirmed != true || !mounted) return;
      final saved = await runWalletAction(
        context,
        dao.attachedDatabase,
        {entry.wallet.id, ?tx.toWalletId},
        () async {
          if (action == _Action.duplicate) {
            await dao.duplicateEntry(id);
          } else {
            await dao.deleteEntry(id);
          }
        },
        warnEmergency: action == _Action.duplicate,
      );
      if (!saved) return;
      snackBar?.show(
        action == _Action.duplicate
            ? tr('Transaction duplicated.')
            : tr('Transaction deleted.'),
      );
    } catch (_) {
      snackBar?.show(
        tr('Could not {0} the transaction.', [action.label.toLowerCase()]),
        error: true,
      );
    } finally {
      _busy = false;
    }
  }

  Future<bool?> _confirm(_Action action) {
    final deleting = action == _Action.delete;
    final payment = tx.planPaymentId != null;
    final title = _title;
    return showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (_) => _TransactionConfirmationDialog(
        action: action,
        message: deleting && entry.assetPurchase != null
            ? tr(
                'Deleting this expense restores the wallet balance. The asset will stay in Assets without a source wallet.',
              )
            : deleting
            ? tr(
                '“{0}” will be permanently deleted and the affected wallet balances will update.',
                [title],
              )
            : tr('Copy “{0}” with the same details and date?{1}{2}', [
                title,
                entry.assetPurchase != null
                    ? tr('\n\nOnly the expense will be copied.')
                    : '',
                payment
                    ? tr('\n\nThe copy also counts toward the linked payment.')
                    : '',
              ]),
      ),
    );
  }

  Future<void> _preview() async {
    if (_busy) return;
    final dialog = TransactionPreviewDialog(
      entry: entry,
      title: _title,
      walletId: widget.walletId,
      currencies: widget.currencies,
    );
    _busy = true;
    try {
      await showDialog<void>(
        context: context,
        animationStyle: AppMotion.sheet(context),
        builder: (_) => dialog,
      );
    } finally {
      _busy = false;
    }
  }

  Widget _content(BuildContext context) {
    final amount = entry.amountFor(widget.walletId);
    final currency = widget.currency;
    final money = formatMoney(
      amount.minor,
      currency.minorUnit,
      currency.symbol,
      showPlus: true,
    );
    final category = entry.category;
    final transactionTitle = _title;
    final title = _transfer ? _transferTitle : transactionTitle;
    final detail =
        entry.loanNote ??
        (title != transactionTitle ? transactionTitle : null) ??
        (_transfer ? context.tr('Transfer') : category?.displayName) ??
        (_incoming ? context.tr('Income') : context.tr('Expense'));

    return ColoredBox(
      color: context.glass?.inset ?? context.colors.surface,
      child: HistoryTransactionRow(
        entry: entry,
        walletId: widget.walletId,
        title: title,
        detail: detail,
        amount: money,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SwipeActionRow(
    actions: [
      for (final action in _Action.values)
        (
          label: action.label,
          icon: action.icon,
          foreground: action.colors(context).onContainer,
          run: () => _run(action),
        ),
    ],
    onTap: _preview,
    child: _content(context),
  );
}

class _TransactionConfirmationDialog extends StatelessWidget {
  const _TransactionConfirmationDialog({
    required this.action,
    required this.message,
  });

  final _Action action;
  final String message;

  @override
  Widget build(BuildContext context) {
    final deleting = action == _Action.delete;
    final colors = context.colors;
    final accent = action.colors(context);

    return Dialog(
      constraints: const BoxConstraints(maxWidth: 320),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space32,
        vertical: AppDimensions.space24,
      ),
      child: SingleChildScrollView(
        padding: AppDimensions.dialogHorizontalPadding.copyWith(
          top: AppDimensions.space24,
          bottom: AppDimensions.space16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: CircleAvatar(
                radius: AppDimensions.space24,
                backgroundColor: accent.container.withValues(alpha: 0.55),
                child: CircleAvatar(
                  radius: AppDimensions.space16,
                  backgroundColor: accent.container,
                  child: Icon(
                    deleting ? PhosphorIconsFill.warningCircle : action.icon,
                    color: accent.onContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            Semantics(
              header: true,
              child: Text(
                context.tr('{0} transaction?', [action.label]),
                textAlign: TextAlign.center,
                style: context.text.titleMedium,
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            ActionFooter(
              children: [
                TextButton(
                  style: AppTheme.trailingTextButton.copyWith(
                    textStyle: WidgetStatePropertyAll(context.text.labelMedium),
                  ),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(context.tr('Cancel')),
                ),
                FilledButton(
                  style: AppTheme.compactConfirmation(
                    context,
                    destructive: deleting,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(action.label),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
