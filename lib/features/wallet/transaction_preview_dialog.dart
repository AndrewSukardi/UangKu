import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/detail_dialog.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/widgets/transaction_photo.dart';

class TransactionPreviewDialog extends ConsumerStatefulWidget {
  const TransactionPreviewDialog({
    super.key,
    required this.entry,
    required this.title,
    required this.walletId,
    required this.currencies,
  });

  final TransactionDetails<Wallet?> entry;
  final String title;
  final int? walletId;
  final Map<String, Currency> currencies;

  @override
  ConsumerState<TransactionPreviewDialog> createState() =>
      _TransactionPreviewState();
}

class _TransactionPreviewState extends ConsumerState<TransactionPreviewDialog> {
  final _snackBar = GlobalKey<AppSnackBarHostState>();
  bool _updatingBookmark = false;

  TransactionEntry get _tx => widget.entry.tx;

  Future<void> _toggleBookmark(TxBookmark? bookmark) async {
    if (_updatingBookmark) return;

    setState(() => _updatingBookmark = true);
    try {
      final dao = ref.read(transactionsDaoProvider);
      if (bookmark == null) {
        await dao.bookmarkTransaction(_tx.id, name: widget.title);
      } else {
        await dao.deleteBookmark(bookmark.id);
        if (mounted) _snackBar.currentState?.show(tr('Bookmark removed.'));
      }
    } catch (_) {
      if (mounted) {
        _snackBar.currentState?.show(
          bookmark == null
              ? tr('Could not save bookmark.')
              : tr('Could not remove bookmark.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _updatingBookmark = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = _tx;
    final transfer = tx.type == TxType.transfer;
    final canBookmark = !transfer && tx.bookmarkUnavailableReason == null;
    final bookmarks = canBookmark ? ref.watch(bookmarksProvider).value : null;
    final bookmark = bookmarks?.where(tx.matchesBookmark).firstOrNull;
    final saved = bookmark != null;

    return DetailDialog(
      title: context.tr('Transaction details'),
      feedbackKey: _snackBar,
      headerAction: canBookmark
          ? IconButton(
              style: AppTheme.secondaryIconButton,
              tooltip: saved
                  ? context.tr('Remove bookmark')
                  : context.tr('Add bookmark'),
              onPressed: _updatingBookmark
                  ? null
                  : () => _toggleBookmark(bookmark),
              icon: _updatingBookmark
                  ? const SizedBox.square(
                      dimension: AppDimensions.iconSize,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      saved
                          ? PhosphorIconsFill.bookmarkSimple
                          : PhosphorIconsRegular.bookmarkSimple,
                      color: context.extra.primaryAction,
                    ),
            )
          : null,
      content: TransactionDetailsContent(
        entry: widget.entry,
        title: widget.title,
        walletId: widget.walletId,
        currencies: widget.currencies,
      ),
    );
  }
}

class TransactionDetailsContent extends ConsumerWidget {
  const TransactionDetailsContent({
    super.key,
    required this.entry,
    required this.title,
    required this.currencies,
    this.walletId,
  });

  final TransactionDetails<Wallet?> entry;
  final String title;
  final int? walletId;
  final Map<String, Currency> currencies;

  String _money(int amount, String? currencyCode, {bool showPlus = false}) {
    final currency = currencies[currencyCode];
    if (currency == null) return '—';
    return formatMoney(
      amount,
      currency.minorUnit,
      currency.symbol,
      showPlus: showPlus,
    );
  }

  Widget _detail(
    String label,
    String value, {
    WalletType? walletType,
    bool isMoney = false,
  }) => DetailRow(
    label: label,
    isMoney: isMoney,
    value: value,
    leadingValue: walletType == null
        ? null
        : WalletSymbol(type: walletType, size: AppDimensions.space16),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tx = entry.tx;
    final transfer = tx.type == TxType.transfer;
    final incoming = entry.incomingFor(walletId);
    final received = tx.toAmountMinor ?? tx.amountMinor;
    final source = entry.sourceCurrency;
    final destination = entry.toWallet?.currency;
    final total = entry.amountFor(walletId);
    final amount = _money(
      total.minor,
      total.currency,
      showPlus: incoming == true,
    );
    final color = switch (incoming) {
      null => context.extra.lavender,
      true => context.extra.success,
      false => context.extra.error,
    };
    final typeLabel = switch (tx.type) {
      TxType.income => context.tr('Income'),
      TxType.expense => context.tr('Expense'),
      TxType.transfer => context.tr('Transfer'),
    };
    final category = entry.category;
    final description = tx.description?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        Center(
          child: TransactionIcon(
            entry: entry,
            accent: transfer ? context.extra.aqua : color,
          ),
        ),
        Text(
          title,
          textAlign: TextAlign.center,
          style: context.text.titleMedium,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText(
            amount,
            style: context.text.displaySmall?.copyWith(
              color: color.onContainer,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ),
        const Divider(),
        _detail(context.tr('Type'), typeLabel),
        if (transfer) ...[
          _detail(
            context.tr('From'),
            entry.walletName,
            walletType: entry.wallet?.type,
          ),
          _detail(
            context.tr('To'),
            entry.toWallet?.name ?? '—',
            walletType: entry.toWallet?.type,
          ),
          _detail(
            context.tr('Sent'),
            _money(tx.amountMinor, source),
            isMoney: true,
          ),
          _detail(
            context.tr('Received'),
            _money(received, destination),
            isMoney: true,
          ),
          if (tx.feeMinor != 0)
            _detail(
              context.tr('Fee'),
              _money(tx.feeMinor, source),
              isMoney: true,
            ),
        ] else ...[
          _detail(
            context.tr('Wallet'),
            entry.walletName,
            walletType: entry.wallet?.type,
          ),
          if (category != null)
            _detail(context.tr('Category'), category.displayName),
        ],
        if (entry.loanNote case final note?) _detail(context.tr('Title'), note),
        _detail(
          context.tr('Date and time'),
          ref.watch(timeFormatProvider).dateAndTime(tx.occurredAtDate),
        ),
        if (tx.recurringRuleId != null)
          _detail(context.tr('Repeat'), context.tr('Recurring transaction')),
        if (tx.planId != null)
          _detail(
            context.tr('Linked plan'),
            tx.planPaymentId == null
                ? context.tr('Disbursement')
                : context.tr('Payment'),
          ),
        if (description.isNotEmpty) ...[
          const Divider(),
          Text(context.tr('Description'), style: context.text.labelMedium),
          Text(description, style: context.text.bodyMedium),
        ],
        if (ref.watch(transactionPhotosProvider(tx.id)).value case final photos?
            when photos.isNotEmpty) ...[
          const Divider(),
          PhotoAttachments(photos: photos),
        ],
      ],
    );
  }
}
