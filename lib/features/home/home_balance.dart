import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/home_providers.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/wallet_card.dart';

class HomeBalance extends StatefulWidget {
  const HomeBalance({
    super.key,
    required this.total,
    this.breakdown = const {},
    this.incomplete = false,
    this.estimated = false,
    required this.currency,
    required this.month,
    required this.today,
    required this.canTransfer,
  });

  final BigInt total;
  final Map<Currency, BigInt> breakdown;
  final bool incomplete, estimated;
  final Currency currency;
  final HomeMonth? month;
  final DateTime today;
  final bool canTransfer;

  @override
  State<HomeBalance> createState() => _HomeBalanceState();
}

class _HomeBalanceState extends State<HomeBalance> {
  bool _hidden = false;
  bool? _expanded;

  @override
  Widget build(BuildContext context) {
    final expanded = _expanded ?? widget.incomplete;
    final unit = widget.currency;
    final flow = widget.month?.flow;
    final daily = widget.month?.today;
    final month = DateFormat.MMM(appLocaleName).format(widget.today);
    final muted = context.colors.onSurfaceVariant;
    final compact = MediaQuery.textScalerOf(context).scale(14) > 18;
    return WalletCardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.incomplete
                      ? context.tr('{0} balance only', [unit.code])
                      : context.tr('Total balance'),
                  style: context.text.labelMedium?.copyWith(color: muted),
                ),
              ),
              IconButton(
                tooltip: _hidden
                    ? context.tr('Show balance')
                    : context.tr('Hide balance'),
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? PhosphorIconsRegular.eyeSlash
                      : PhosphorIconsRegular.eye,
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: MoneyText(
              _hidden
                  ? '••••••'
                  : '${widget.estimated ? '≈ ' : ''}${formatMoneyTotal(widget.total, unit.minorUnit, unit.symbol)}',
              semanticsLabel: _hidden ? context.tr('Balance hidden') : null,
              style: context.text.displayMedium?.copyWith(
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
          if (widget.breakdown.isNotEmpty &&
              (widget.breakdown.length > 1 ||
                  widget.estimated ||
                  widget.incomplete)) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _expanded = !expanded),
                icon: Icon(
                  expanded
                      ? PhosphorIconsRegular.caretUp
                      : PhosphorIconsRegular.caretDown,
                ),
                label: Text(
                  widget.breakdown.length == 1
                      ? context.tr('Original balance')
                      : context.tr('{0} currencies', [widget.breakdown.length]),
                ),
              ),
            ),
            if (expanded)
              for (final e in widget.breakdown.entries)
                Row(
                  children: [
                    Text(
                      e.key.code,
                      style: context.text.labelMedium?.copyWith(color: muted),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: MoneyText(
                          _hidden
                              ? '••••'
                              : formatMoneyTotal(
                                  e.value,
                                  e.key.minorUnit,
                                  e.key.symbol,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
          ],
          const Divider(height: AppDimensions.space24),
          if (widget.month?.missingRates.isNotEmpty == true)
            Text(
              context.tr('{0} activity only', [unit.code]),
              style: context.text.labelMedium,
            ),
          LayoutBuilder(
            builder: (context, bounds) {
              final stack = compact || bounds.maxWidth < 260;
              final cells = [
                for (final income in [true, false])
                  _FlowCell(
                    income: income,
                    month: month,
                    currency: unit,
                    amount: income ? flow?.incomeMinor : flow?.expenseMinor,
                    daily: income ? daily?.incomeMinor : daily?.expenseMinor,
                    hidden: _hidden,
                  ),
              ];
              if (stack) {
                return Column(spacing: AppDimensions.space8, children: cells);
              }
              return Row(
                spacing: AppDimensions.space8,
                children: [for (final cell in cells) Expanded(child: cell)],
              );
            },
          ),
          const SizedBox(height: AppDimensions.space16),
          _QuickActions(canTransfer: widget.canTransfer),
        ],
      ),
    );
  }
}

class _FlowCell extends StatelessWidget {
  const _FlowCell({
    required this.income,
    required this.month,
    required this.currency,
    required this.amount,
    required this.daily,
    required this.hidden,
  });

  final bool income, hidden;
  final String month;
  final Currency currency;
  final int? amount, daily;

  @override
  Widget build(BuildContext context) {
    final accent = income ? context.extra.success : context.extra.error;
    final caption = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    String money(int? value) => hidden
        ? '••••'
        : value == null
        ? '—'
        : formatMoney(
            income ? value : -value,
            currency.minorUnit,
            currency.symbol,
            showPlus: income,
          );
    return Row(
      spacing: AppDimensions.space8,
      children: [
        IconBadge(
          size: AppDimensions.space32,
          background: accent.container,
          child: Icon(
            income
                ? PhosphorIconsRegular.arrowDown
                : PhosphorIconsRegular.arrowUp,
            color: accent.onContainer,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$month ${income ? context.tr("income") : context.tr("expenses")}',
                style: caption,
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: MoneyText(
                  money(amount),
                  style: context.text.titleSmall?.copyWith(
                    color: accent.onContainer,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
              if (daily != null && !hidden)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MoneyText(
                    context.tr('Today {0}', [money(daily)]),
                    symbol: currency.symbol,
                    style: caption,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.canTransfer});
  final bool canTransfer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final vertical =
          bounds.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 21;
      Widget button(TxType type, String label, IconData icon) {
        final primary = type == TxType.income;
        final transfer = type == TxType.transfer;
        final colors = context.colors;
        final style = FilledButton.styleFrom(
          backgroundColor: primary
              ? colors.primary
              : transfer
              ? context.controlColor
              : colors.primaryContainer,
          foregroundColor: primary
              ? colors.onPrimary
              : transfer
              ? colors.onSurface
              : colors.onPrimaryContainer,
          side: transfer ? BorderSide(color: colors.outlineVariant) : null,
          minimumSize: const Size(0, AppDimensions.touchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space4,
            vertical: AppDimensions.space8,
          ),
          textStyle: context.text.labelMedium,
        );
        return Expanded(
          child: FilledButton(
            style: style,
            onPressed: transfer && !canTransfer
                ? null
                : () => TransactionPage.open(context, type: type),
            child: vertical
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: AppDimensions.space4,
                    children: [
                      Icon(icon),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      }

      return Row(
        spacing: AppDimensions.space8,
        children: [
          button(
            TxType.income,
            context.tr('Income'),
            PhosphorIconsRegular.plus,
          ),
          button(
            TxType.expense,
            context.tr('Expense'),
            PhosphorIconsRegular.minus,
          ),
          button(
            TxType.transfer,
            context.tr('Transfer'),
            PhosphorIconsRegular.arrowsLeftRight,
          ),
        ],
      );
    },
  );
}
