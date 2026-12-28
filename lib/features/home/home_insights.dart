import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/home_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/section_heading.dart';

class FinancialHealth extends StatelessWidget {
  const FinancialHealth({
    super.key,
    required this.flow,
    required this.currency,
  });

  final PeriodSummary flow;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final net = flow.netMinor;
    final income = flow.incomeMinor;
    final deficit = net < 0;
    final rate = income > 0 ? net / income : 0.0;
    final accent = deficit ? context.extra.error : context.extra.success;
    final amount = formatMoney(net.abs(), currency.minorUnit, currency.symbol);
    return RaisedSurface(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppDimensions.space8,
          children: [
            Wrap(
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppDimensions.space8,
                  children: [
                    Icon(
                      PhosphorIconsRegular.shieldCheck,
                      color: context.extra.primaryAction,
                    ),
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          context.tr('Financial health'),
                          style: context.text.titleMedium,
                        ),
                      ),
                    ),
                  ],
                ),
                if (deficit || income > 0)
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: accent.container,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.space8,
                        vertical: AppDimensions.space4,
                      ),
                      child: Text(
                        deficit
                            ? context.tr('Deficit')
                            : context.tr('{0}% saved', [(rate * 100).round()]),
                        style: context.text.labelSmall?.copyWith(
                          color: accent.onContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (income == 0 && !deficit)
              Text(
                context.tr(
                  'Record income and expenses to see how much you save this month.',
                ),
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              )
            else
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: deficit
                          ? context.tr('Expenses exceed income by ')
                          : context.tr('You’ve saved '),
                    ),
                    moneySpan(context, amount, style: context.text.titleSmall),
                    TextSpan(text: context.tr(' this month.')),
                  ],
                ),
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            if (income > 0 && !deficit)
              LinearProgressIndicator(
                value: rate.clamp(0.0, 1.0),
                semanticsLabel: context.tr('Share of income saved'),
                color: context.colors.primary,
                backgroundColor: context.colors.surfaceContainer,
                minHeight: AppDimensions.space8,
                borderRadius: AppDimensions.controlRadius,
              ),
          ],
        ),
      ),
    );
  }
}

class SpendingHighlights extends ConsumerWidget {
  const SpendingHighlights({
    super.key,
    required this.spending,
    this.combined = false,
    required this.total,
    required this.currency,
    required this.today,
  });

  final List<HomeSpending> spending;
  final bool combined;
  final int total;
  final Currency currency;
  final DateTime today;

  String _name(HomeSpending item) =>
      item.category?.category.displayName ?? tr('Uncategorized');
  String _money(HomeSpending item) =>
      formatMoney(item.amount, currency.minorUnit, currency.symbol);
  String _share(HomeSpending item) => total == 0
      ? tr('0% of spend')
      : tr('{0}% of spend', [(item.amount * 100 / total).round()]);

  void _breakdown(BuildContext context) => showPickerSheet<void>(
    context: context,
    builder: (context) => PickerSheetBody(
      title: context.tr('Spending breakdown'),
      subtitle: DateFormat.yMMMM(appLocaleName).format(today),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppDimensions.space24),
        itemCount: spending.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = spending[index];
          return ListTile(
            leading: CategoryIcon(
              item: item.category,
              background: context.extra.aqua.container,
              size: AppDimensions.space32 + AppDimensions.space8,
            ),
            title: Text(_name(item)),
            subtitle: Text(_share(item)),
            trailing: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .36,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: MoneyText(_money(item), style: context.text.titleSmall),
              ),
            ),
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets =
        ref.watch(budgetProgressProvider).value ?? const <BudgetProgress>[];
    final start = DateTime(today.year, today.month);
    final end = DateTime(today.year, today.month + 1, 0);
    BudgetProgress? matchingBudget(HomeSpending item) {
      final id = item.category?.category.id;
      if (id == null) return null;
      final matches = budgets.where((budget) {
        return budget.isCombined == combined &&
            budget.missingRates.isEmpty &&
            budget.walletId == null &&
            (budget.walletIds?.isEmpty ?? true) &&
            budget.currency == currency.code &&
            budget.categoryId == id &&
            budget.spentMinor == item.amount &&
            DateTime.parse(budget.periodStart) == start &&
            DateTime.parse(budget.periodEnd) == end;
      });
      return matches.length == 1 ? matches.single : null;
    }

    Widget card(int index) {
      final item = spending[index];
      final budget = matchingBudget(item);
      final accent = index == 0 ? context.extra.aqua : context.extra.peach;
      final labelColor = switch (budget?.status) {
        'over' => context.extra.error.foreground,
        'warning' => context.extra.warning.foreground,
        _ => context.colors.onSurfaceVariant,
      };
      return RaisedSurface(
        child: InkWell(
          onTap: () => _breakdown(context),
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: AppDimensions.space4,
                  children: [
                    CategoryIcon(
                      item: item.category,
                      background: accent.container,
                      size: AppDimensions.space32 + AppDimensions.space8,
                    ),
                    Expanded(
                      child: Text(
                        budget == null
                            ? _share(item)
                            : context.tr('{0}% used', [
                                budget.usedPercent.round(),
                              ]),
                        style: context.text.labelSmall?.copyWith(
                          color: labelColor,
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space8),
                Text(
                  _name(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: MoneyText(
                    _money(item),
                    style: context.text.headlineSmall?.copyWith(
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        SectionHeading(
          title: context.tr('Spending highlights'),
          actionLabel: spending.isEmpty ? null : context.tr('See breakdown'),
          onAction: () => context.go('/analytics'),
        ),
        if (spending.isEmpty)
          RaisedSurface(
            child: Padding(
              padding: EdgeInsets.all(AppDimensions.space16),
              child: Text(context.tr('No expenses this month.')),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, bounds) {
              final cards = [
                for (var i = 0; i < spending.length && i < 2; i++) card(i),
              ];
              if (bounds.maxWidth <
                  MediaQuery.textScalerOf(context).scale(14) * 21) {
                return Column(spacing: AppDimensions.space8, children: cards);
              }
              return Row(
                spacing: AppDimensions.space16,
                children: [for (final child in cards) Expanded(child: child)],
              );
            },
          ),
      ],
    );
  }
}
