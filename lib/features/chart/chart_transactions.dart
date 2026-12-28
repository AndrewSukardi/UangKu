import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/features/wallet/transaction_preview_dialog.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/history_day_card.dart';
import 'package:UangKu/widgets/history_transaction_row.dart';
import 'package:UangKu/widgets/initial_balance_row.dart';
import 'package:UangKu/widgets/money_text.dart';

import 'chart_components.dart';

class ChartTransactions extends ConsumerWidget {
  const ChartTransactions({
    super.key,
    required this.entries,
    required this.currencies,
    this.openings = const [],
    this.walletId,
    this.walletIds = const {},
    this.showDayHeading = true,
  });

  final List<TransactionListItem> entries;
  final List<WalletOpening> openings;
  final Map<String, Currency> currencies;
  final int? walletId;
  final Set<int> walletIds;
  final bool showDayHeading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget row(TransactionListItem entry) => ChartTransactionRow(
      key: ValueKey(entry.tx.id),
      entry: entry,
      currencies: currencies,
      walletId: walletId ?? entry.viewingWalletFor(walletIds),
    );

    final today = showDayHeading ? ref.watch(localDayProvider) : null;
    final groups = groupHistoryRows([
      for (final entry in entries)
        (time: entry.tx.occurredAtDate, build: () => row(entry)),
      for (final opening in openings)
        if (currencies[opening.wallet.currency] case final currency?)
          (
            time: opening.time,
            build: () => InitialBalanceRow(
              key: ValueKey(('opening', opening.wallet.id)),
              opening: opening,
              currency: currency,
            ),
          ),
    ]);
    final days = groups.keys.toList();
    return SliverList.builder(
      itemCount: days.length,
      itemBuilder: (context, index) {
        final day = days[index];
        return HistoryDayCard(
          key: ValueKey(('history', day)),
          label: today == null
              ? null
              : historyDayLabel(day, today, includeWeekday: true),
          first: index == 0,
          rows: [for (final item in groups[day]!) item.build()],
        );
      },
    );
  }
}

class ChartTransactionRow extends StatelessWidget {
  const ChartTransactionRow({
    super.key,
    this.dayLabel,
    required this.entry,
    required this.currencies,
    required this.walletId,
  });

  final TransactionListItem entry;
  final String? dayLabel;
  final int? walletId;
  final Map<String, Currency> currencies;

  @override
  Widget build(BuildContext context) {
    final tx = entry.tx;
    final wallet = entry.wallet;
    final destination = entry.toWallet;
    final transfer = tx.type == TxType.transfer;
    final incoming = entry.incomingFor(walletId);
    final title = entry.historyTitle;
    final total = entry.amountFor(walletId);
    final amount = chartMoney(
      total.minor,
      currencies[total.currency],
      showPlus: incoming == true,
    );
    final received =
        incoming == null &&
            destination != null &&
            destination.currency != wallet.currency
        ? chartMoney(
            tx.toAmountMinor ?? tx.amountMinor,
            currencies[destination.currency],
          )
        : null;
    void preview() => showDialog<void>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (_) => TransactionPreviewDialog(
        entry: entry,
        title: title,
        walletId: walletId,
        currencies: currencies,
      ),
    );

    final detail = transfer ? title : wallet.name;
    return InkWell(
      onTap: preview,
      child: HistoryTransactionRow(
        entry: entry,
        walletId: walletId,
        title: transfer ? entry.transferTitle : title,
        detail: dayLabel == null ? detail : '$dayLabel · $detail',
        amount: amount,
        received: received,
      ),
    );
  }
}

class TransactionSummary extends ConsumerWidget {
  const TransactionSummary({
    super.key,
    required this.entries,
    required this.currencies,
    this.walletId,
    this.walletIds = const {},
    this.emptyCurrency,
    this.filters = '',
    this.compact = false,
  });

  final List<TransactionListItem>? entries;
  final Map<String, Currency> currencies;
  final int? walletId;
  final Set<int> walletIds;
  final String? emptyCurrency;
  final String filters;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = entries;
    final count = items?.length ?? 0;
    final totals = <String, BigInt>{};
    if (items != null) {
      // Sum magnitudes, counting only the primary amount of each transfer.
      for (final entry in items) {
        final amount = entry.amountFor(
          walletId ?? entry.viewingWalletFor(walletIds),
        );
        totals[amount.currency] =
            (totals[amount.currency] ?? BigInt.zero) +
            BigInt.from(amount.minor).abs();
      }
      if (items.isEmpty) {
        final code =
            emptyCurrency ??
            ref.watch(settingProvider(defaultCurrencyKey)) ??
            'IDR';
        totals[code] = BigInt.zero;
      }
    }

    String amountFor(String code) {
      final currency = currencies[code];
      if (currency == null) return '—';
      return formatMoneyTotal(
        totals[code]!,
        currency.minorUnit,
        totals.length > 1 ? code : currency.symbol,
      );
    }

    final color = compact
        ? context.colors.onSurface
        : context.colors.onPrimaryContainer;
    final amountStyle =
        (compact ? context.text.headlineSmall : context.text.displaySmall)
            ?.copyWith(
              color: color,
              fontFeatures: AppTypography.tabularFigures,
            );
    return Padding(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: compact ? AppDimensions.space16 : AppDimensions.space8,
        bottom: compact ? AppDimensions.space8 : AppDimensions.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppDimensions.space8,
        children: [
          Row(
            spacing: AppDimensions.space16,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppDimensions.space4,
                  children: [
                    Text(
                      context.tr('Total transactions'),
                      style: context.text.bodyMedium?.copyWith(color: color),
                    ),
                    for (final code in totals.keys.toList()..sort())
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: MoneyText(amountFor(code), style: amountStyle),
                      ),
                  ],
                ),
              ),
              if (totals.isNotEmpty)
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: compact
                        ? context.colors.primaryContainer
                        : context.colors.surface,
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.space16,
                      vertical: AppDimensions.space4,
                    ),
                    child: Text(
                      '$count',
                      semanticsLabel: count == 1
                          ? context.tr('1 transaction')
                          : context.tr('{0} transactions', [count]),
                      style: context.text.labelMedium?.copyWith(
                        color: compact
                            ? context.colors.onPrimaryContainer
                            : null,
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (filters.isNotEmpty)
            Text(
              filters,
              style: context.text.labelSmall?.copyWith(color: color),
            ),
        ],
      ),
    );
  }
}
