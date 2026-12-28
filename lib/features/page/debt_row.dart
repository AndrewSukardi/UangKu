import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/features/page/debt_filters.dart';
import 'package:UangKu/features/page/loan_repayment.dart';
import 'package:UangKu/features/page/plan_details_dialog.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/money_text.dart';

VoidCallback? cardPaymentAction(
  BuildContext context,
  WalletBalance balance,
  Wallet? wallet,
  Currency? currency,
) {
  if (balance.paymentDueMinor <= 0 || wallet == null || currency == null) {
    return null;
  }
  return () => TransactionPage.openCardPayment(
    context,
    card: wallet,
    currency: currency,
    paymentDueMinor: balance.paymentDueMinor,
  );
}

class DebtAmounts extends StatelessWidget {
  const DebtAmounts(
    this.amounts, {
    super.key,
    required this.style,
    this.start = false,
  });

  final List<String> amounts;
  final TextStyle? style;
  final bool start;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: start
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.end,
    children: [
      for (final amount in amounts)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText(
            amount,
            style: style?.copyWith(fontFeatures: AppTypography.tabularFigures),
          ),
        ),
    ],
  );
}

class DebtRow extends StatelessWidget {
  const DebtRow({
    super.key,
    required this.onTap,
    required this.title,
    required this.detail,
    required this.amount,
    this.progress,
    this.type,
    this.leading,
    this.overdue = false,
    required this.onAction,
  }) : assert(type != null || leading != null);

  factory DebtRow.loan({
    required BuildContext context,
    required PlanSummary item,
    required Map<String, Currency> currencies,
    required String amount,
  }) {
    final date = DateFormat.MMMd(appLocaleName);
    final plan = item.plan;
    final collect = plan.kind == PlanKind.receivable;
    final person = plan.counterparty?.trim() ?? '';
    final note = plan.note?.trim() ?? '';
    final start = loanStartDate(item);
    return DebtRow(
      key: ValueKey(('loan', plan.id)),
      onTap: () =>
          PlanDetailsDialog(plan: plan, remaining: amount).show(context),
      title: person.isEmpty ? plan.name : person,
      detail: note.isEmpty
          ? tr('Since {0}', [date.format(start)])
          : '$note · ${date.format(start)}',
      amount: amount,
      progress: item.totalMinor > 0 ? item.paidMinor / item.totalMinor : null,
      type: collect ? DebtType.receivables : DebtType.loans,
      onAction: !currencies.containsKey(plan.currency)
          ? null
          : () async {
              final recorded = await LoanRepaymentPage.open(context, [
                item,
              ], currencies);
              if (recorded == true && context.mounted) {
                AppSnackBarHost.maybeOf(context)?.show(
                  collect
                      ? tr('Collection recorded.')
                      : tr('Payment recorded.'),
                );
              }
            },
    );
  }

  final Widget? leading;
  final bool overdue;
  final VoidCallback onTap;
  final String title, detail, amount;
  final double? progress;
  final DebtType? type;
  final VoidCallback? onAction;

  String _percent(double ratio) {
    final rounded = (ratio * 100).round();
    if (rounded == 0 && ratio > 0) return '<1%';
    if (rounded == 100 && ratio < 1) return '>99%';
    return '$rounded%';
  }

  @override
  Widget build(BuildContext context) {
    final accent = switch (type) {
      null => context.extra.warning,
      DebtType.cards => context.extra.aqua,
      DebtType.loans => context.extra.lavender,
      DebtType.receivables => context.extra.mint,
    };
    final action = type == DebtType.receivables
        ? context.tr('Collect')
        : context.tr('Pay');
    final label = type == DebtType.receivables
        ? context.tr('collected')
        : context.tr('paid');
    final secondary = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    Widget balance({bool stacked = false}) => Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        DebtAmounts(
          [amount],
          style: context.text.titleSmall?.copyWith(
            color: switch (type) {
              DebtType.loans => context.extra.error.foreground,
              DebtType.receivables => context.extra.success.foreground,
              _ => context.colors.onSurface,
            },
          ),
        ),
        if (progress case final ratio?)
          Text('${_percent(ratio)} $label', style: secondary),
      ],
    );
    final info = Row(
      spacing: AppDimensions.space8,
      children: [
        leading ??
            CircleAvatar(
              radius: AppDimensions.iconSize,
              backgroundColor: accent.container,
              foregroundColor: accent.onContainer,
              child: Icon(type!.icon, size: AppDimensions.iconSize),
            ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.text.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: overdue
                    ? secondary?.copyWith(color: context.extra.error.foreground)
                    : secondary,
              ),
            ],
          ),
        ),
      ],
    );
    final button = FilledButton(
      style: AppTheme.compactConfirmation(context).copyWith(
        padding: const WidgetStatePropertyAll(
          AppDimensions.formHorizontalPadding,
        ),
      ),
      onPressed: onAction,
      child: Text(action, semanticsLabel: '$action $title'),
    );
    final row = LayoutBuilder(
      builder: (context, bounds) {
        final titleSize = MediaQuery.textScalerOf(
          context,
        ).scale(context.text.titleSmall!.fontSize!);
        if (bounds.maxWidth < titleSize * 19) {
          return Column(
            spacing: AppDimensions.space8,
            children: [
              info,
              Row(
                spacing: AppDimensions.space8,
                children: [
                  Expanded(child: balance(stacked: true)),
                  button,
                ],
              ),
            ],
          );
        }
        return Row(
          spacing: AppDimensions.space8,
          children: [
            Expanded(child: info),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bounds.maxWidth * .36),
              child: balance(),
            ),
            button,
          ],
        );
      },
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppDimensions.formHorizontalPadding.copyWith(
          top: AppDimensions.space8,
          bottom: progress == null
              ? AppDimensions.space8
              : AppDimensions.space16,
        ),
        child: Column(
          spacing: AppDimensions.space8,
          children: [
            row,
            if (progress case final ratio?)
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: AppDimensions.space4,
                  color: context.colors.primary,
                  backgroundColor: context.colors.surfaceContainerHighest,
                  borderRadius: AppDimensions.controlRadius,
                  trackGap: 0,
                  stopIndicatorRadius: 0,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
