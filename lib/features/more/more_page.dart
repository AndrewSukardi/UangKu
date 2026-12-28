import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/page/all_debt_page.dart';
import 'package:UangKu/features/page/assets_page.dart';
import 'package:UangKu/features/page/loans.dart';
import 'package:UangKu/features/settings/settings_page.dart';
import 'package:UangKu/features/target/target_page.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/main_header.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/preference_panel.dart';

class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debts = ref.watch(openDebtsProvider).value;
    final cards = ref
        .watch(walletBalancesProvider)
        .value
        ?.where((balance) => balance.usedCreditMinor > 0)
        .length;
    final receivables = ref.watch(openReceivablesProvider).value;
    final categories = ref.watch(categoriesProvider(null)).value;
    final budgets = ref.watch(budgetProgressProvider).value;
    final purchases = ref.watch(assetPurchaseCountProvider).value;
    final overBudget = budgets
        ?.where((budget) => budget.remainingMinor < 0)
        .length;

    void open(Widget page) => Navigator.of(
      context,
      rootNavigator: true,
    ).push(AppRoute.slideUp<void>(page));

    return Scaffold(
      appBar: MainHeader(title: context.tr('More')),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: AppDimensions.formHorizontalPadding.copyWith(
            top: AppDimensions.space8,
            bottom: AppDimensions.bottomNavigationClearance,
          ),
          children: [
            PreferenceHeading(context.tr('Tools')),
            const SizedBox(height: AppDimensions.space8),
            _ToolCard(
              title: context.tr('History'),
              fullWidth: true,
              summary: context.tr('All entries'),
              icon: PhosphorIconsRegular.receipt,
              fill: context.extra.peach.container,
              foreground: context.extra.peach.foreground,
              onTap: () => open(const TransactionHistoryPage()),
            ),
            const SizedBox(height: AppDimensions.space8),
            _ToolCard(
              title: context.tr('All Debts'),
              fullWidth: true,
              summary: debts == null || cards == null
                  ? null
                  : context.tr('{0} outstanding', [cards + debts.length]),
              icon: PhosphorIconsRegular.creditCard,
              fill: context.extra.rose.container,
              foreground: context.extra.rose.foreground,
              onTap: () => open(const AllDebtPage()),
            ),
            const SizedBox(height: AppDimensions.space8),
            Row(
              spacing: AppDimensions.space8,
              children: [
                Expanded(
                  child: _ToolCard(
                    title: context.tr('Categories'),
                    summary: categories == null
                        ? null
                        : context.tr('{0} tags', [categories.length]),
                    icon: PhosphorIconsRegular.shapes,
                    fill: context.colors.primaryContainer,
                    foreground: context.colors.onPrimaryContainer,
                    onTap: () => open(const TargetPage.categories()),
                  ),
                ),
                Expanded(
                  child: _ToolCard(
                    title: context.tr('Budgets'),
                    summary: switch (overBudget) {
                      null => null,
                      0 =>
                        budgets!.isEmpty
                            ? context.tr('No budgets yet')
                            : context.tr('On track'),
                      _ => context.tr('{0} over budget', [overBudget]),
                    },
                    icon: PhosphorIconsRegular.chartPieSlice,
                    fill: context.extra.mint.container,
                    foreground: context.extra.mint.foreground,
                    onTap: () => open(const TargetPage.budgets()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.space8),
            Row(
              spacing: AppDimensions.space8,
              children: [
                Expanded(
                  child: _ToolCard(
                    title: context.tr('Loans'),
                    summary: debts == null || receivables == null
                        ? null
                        : context.tr('{0} active', [
                            debts.length + receivables.length,
                          ]),
                    icon: PhosphorIconsRegular.arrowsLeftRight,
                    fill: context.extra.blue.container,
                    foreground: context.extra.blue.foreground,
                    onTap: () => open(const LoansPage()),
                  ),
                ),
                Expanded(
                  child: _ToolCard(
                    title: context.tr('Assets'),
                    summary: switch (purchases) {
                      null => null,
                      1 => context.tr('1 purchase'),
                      _ => context.tr('{0} purchases', [purchases]),
                    },
                    icon: PhosphorIconsRegular.treasureChest,
                    fill: context.extra.lavender.container,
                    foreground: context.extra.lavender.foreground,
                    onTap: () => open(const AssetsPage()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.space24),
            PreferencePanel(
              child: PreferenceRow(
                title: context.tr('App settings'),
                leading: const Icon(PhosphorIconsRegular.gear),
                onTap: () => open(const SettingsPage()),
              ),
            ),
          ].staggered(),
        ),
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.title,
    this.summary,
    this.fullWidth = false,
    required this.icon,
    required this.fill,
    required this.foreground,
    required this.onTap,
  });

  final String title;
  final String? summary;
  final bool fullWidth;
  final IconData icon;
  final Color fill, foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconBadge = CircleAvatar(
      radius: AppDimensions.space16,
      backgroundColor: fill,
      foregroundColor: foreground,
      child: Icon(icon, size: AppDimensions.iconSize),
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppDimensions.space4,
      children: [
        Text(title, style: context.text.titleSmall),
        Text(
          summary ?? ' ',
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    return PreferencePanel(
      child: Pressable.feedback(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space16),
            child: fullWidth
                ? Row(
                    spacing: AppDimensions.space16,
                    children: [
                      iconBadge,
                      Expanded(child: labels),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppDimensions.space8,
                    children: [iconBadge, labels],
                  ),
          ),
        ),
      ),
    );
  }
}
