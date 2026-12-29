import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/features/settings/currency_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/features/target/category_badge.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/page/budget.dart';
import 'package:UangKu/features/page/category.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/add_icon_button.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/currency_filter.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/main_header.dart';

enum _PlanTab { categories, budgets }

class TargetPage extends StatelessWidget {
  const TargetPage({
    super.key,
    this.showCategories = false,
    this.canClose = false,
  }) : _only = null,
       initialCurrency = null;

  const TargetPage.categories({super.key})
    : _only = _PlanTab.categories,
      initialCurrency = null,
      canClose = true,
      showCategories = true;

  const TargetPage.budgets({super.key, this.initialCurrency})
    : _only = _PlanTab.budgets,
      canClose = true,
      showCategories = false;

  static Future<void> openBudget(
    BuildContext context, {
    CategoryWithIcon? category,
  }) async {
    final navigator = Navigator.of(context);
    final overview = navigator.push(
      AppRoute.slideUp<void>(const TargetPage(canClose: true)),
    );
    await BudgetPage.open(context, category: category);
    await overview;
  }

  final bool showCategories;
  final bool canClose;
  final _PlanTab? _only;
  final String? initialCurrency;

  @override
  Widget build(BuildContext context) {
    if (_only == _PlanTab.categories) {
      return const _CategoriesTab(standalone: true);
    }
    if (_only == _PlanTab.budgets) {
      return _BudgetsTab(standalone: true, initialCurrency: initialCurrency);
    }
    return DefaultTabController(
      length: _PlanTab.values.length,
      initialIndex: showCategories
          ? _PlanTab.categories.index
          : _PlanTab.budgets.index,
      animationDuration: AppMotion.transitionFor(context),
      child: Scaffold(
        appBar: canClose
            ? AppBar(
                centerTitle: true,
                toolbarHeight: AppDimensions.controlHeight,
                titleTextStyle: context.text.titleMedium,
                title: Text(context.tr('Spending plan')),
              )
            : MainHeader(title: context.tr('Spending plan')),
        body: const Column(
          children: [
            SizedBox(height: AppDimensions.space8),
            Padding(
              padding: AppDimensions.formHorizontalPadding,
              child: _PlanTabs(),
            ),
            Expanded(
              child: TabBarView(children: [_CategoriesTab(), _BudgetsTab()]),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanTabs extends StatelessWidget {
  const _PlanTabs();

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => FormTypeTabs(
        appearance: FormTypeTabsAppearance.pill,
        labels: {
          _PlanTab.categories: context.tr('Categories'),
          _PlanTab.budgets: context.tr('Budgets'),
        },
        selected: _PlanTab.values[controller.index],
        onSelected: (tab) {
          FocusScope.of(context).unfocus();
          controller.animateTo(tab.index);
        },
      ),
    );
  }
}

class _BudgetsTab extends ConsumerStatefulWidget {
  const _BudgetsTab({this.standalone = false, this.initialCurrency});

  final bool standalone;
  final String? initialCurrency;

  @override
  ConsumerState<_BudgetsTab> createState() => _BudgetsTabState();
}

class _BudgetsTabState extends ConsumerState<_BudgetsTab> {
  late String? _currency = widget.initialCurrency;

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(budgetProgressProvider);
    final currencies = ref.watch(currenciesProvider);
    final categories = ref.watch(categoriesProvider(CategoryType.expense));
    final wallets = ref.watch(
      walletsWithIconProvider(const WalletFilter(includeArchived: true)),
    );
    final walletNames = {
      for (final item in wallets.value ?? const <WalletWithIcon>[])
        item.wallet.id: item.wallet.name,
    };
    final categoryById = {
      for (final item in categories.value ?? const <CategoryWithIcon>[])
        item.category.id: item,
    };
    final currencyByCode = {
      for (final item in currencies.value ?? const <Currency>[])
        item.code: item,
    };

    final grouped = <String, List<BudgetProgress>>{};
    for (final budget in progress.value ?? const <BudgetProgress>[]) {
      (grouped[budget.currency] ??= []).add(budget);
    }
    final codes = {
      for (final item in wallets.value ?? const <WalletWithIcon>[])
        if (!item.wallet.isArchived) item.wallet.currency,
      ...grouped.keys,
      ?widget.initialCurrency,
    }.toList();
    final selected = codes.contains(_currency) ? _currency : null;
    final visible = selected == null
        ? codes.where(grouped.containsKey)
        : [selected];
    void addBudget() => BudgetPage.open(context, initialCurrency: selected);

    final list = ListView(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space16,
        bottom: AppDimensions.bottomNavigationClearance,
      ),
      children: [
        if (!widget.standalone) ...[
          FilledButton.icon(
            onPressed: addBudget,
            icon: const Icon(PhosphorIconsRegular.plus),
            label: Text(context.tr('New budget')),
          ),
          const SizedBox(height: AppDimensions.space16),
        ],
        if (codes.length > 1) ...[
          CurrencyFilter(
            codes: codes,
            selected: selected,
            onChanged: (code) => setState(() => _currency = code),
          ),
          const SizedBox(height: AppDimensions.space8),
        ],
        if (progress.hasError)
          ListTile(title: Text(context.tr('Could not load budgets')))
        else if (!progress.hasValue)
          const Center(child: CircularProgressIndicator())
        else if (grouped.isEmpty ||
            (selected != null && !grouped.containsKey(selected)))
          ListTile(
            title: Text(
              selected == null
                  ? context.tr('No budgets yet')
                  : context.tr('No budgets in {0} yet', [selected]),
            ),
            subtitle: Text(
              context.tr('Set a limit for a category or all expenses.'),
            ),
          )
        else
          for (final code in visible) ...[
            if (selected == null && grouped.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppDimensions.space8,
                ),
                child: CurrencyHeading(
                  code: code,
                  name: currencyByCode[code]?.displayName,
                ),
              ),
            for (final budget in grouped[code]!)
              _BudgetCard(
                key: ValueKey(budget.budgetId),
                budget: budget,
                category: categoryById[budget.categoryId],
                currency: currencyByCode[budget.currency],
                walletScope: switch (budget.walletIds) {
                  [] => context.tr('No selected wallets'),
                  null when budget.isCombined => context.tr(
                    'Combined · All wallets',
                  ),
                  final ids? when budget.isCombined => context.tr(
                    'Combined · {0} wallets',
                    [ids.length],
                  ),
                  [final id] =>
                    walletNames[id] ?? context.tr('Selected wallet'),
                  final ids? => context.tr('{0} wallets · {1}', [
                    ids.length,
                    budget.currency,
                  ]),
                  null when budget.walletId != null =>
                    walletNames[budget.walletId] ??
                        context.tr('Selected wallet'),
                  null => context.tr('All {0} wallets', [budget.currency]),
                },
              ),
          ],
      ].staggered(),
    );
    if (!widget.standalone) return list;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Budgets')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          AddIconButton(
            tooltip: context.tr('New budget'),
            onPressed: addBudget,
          ),
        ],
      ),
      body: SafeArea(child: list),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    super.key,
    required this.budget,
    required this.walletScope,
    this.category,
    this.currency,
  });

  final BudgetProgress budget;
  final String walletScope;
  final CategoryWithIcon? category;
  final Currency? currency;

  String _money(int amount) {
    final value = formatBudgetAmount(amount, currency?.minorUnit ?? 0);
    return '${currency?.symbol ?? budget.currency} $value';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barColor = switch (budget.status) {
      'over' => colors.error,
      'warning' => context.extra.warning.foreground,
      _ => context.extra.primaryAction,
    };
    final scope =
        category?.category.displayName ??
        (budget.categoryId == null
            ? context.tr('All expenses')
            : context.tr('Category budget'));

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: FormFieldSurface(
        child: Pressable.feedback(
          child: InkWell(
            onTap: () => BudgetPage.open(
              context,
              category: category,
              budgetId: budget.budgetId,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CategoryIcon(
                        item: category,
                        background: colors.secondaryContainer,
                        size: 40,
                      ),
                      const SizedBox(width: AppDimensions.space8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              budget.name,
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              scope == budget.name
                                  ? walletScope
                                  : '$scope · $walletScope',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(PhosphorIconsBold.caretRight),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.space16),
                  if (budget.missingRates.isNotEmpty)
                    MissingRates(
                      codes: budget.missingRates,
                      master: budget.currency,
                    )
                  else ...[
                    MoneyText(
                      context.tr('{0} of {1}', [
                        _money(budget.spentMinor),
                        _money(budget.budgetMinor),
                      ]),
                      symbol: currency?.symbol ?? budget.currency,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space8),
                    LinearProgressIndicator(
                      value: (budget.usedPercent / 100).clamp(0.0, 1.0),
                      color: barColor,
                      borderRadius: AppDimensions.controlRadius,
                      minHeight: 6,
                      semanticsLabel: context.tr('Budget used'),
                    ),
                    const SizedBox(height: AppDimensions.space8),
                    MoneyText(
                      budget.remainingMinor < 0
                          ? context.tr('{0} over budget', [
                              _money(-budget.remainingMinor),
                            ])
                          : context.tr('{0} left', [
                              _money(budget.remainingMinor),
                            ]),
                      symbol: currency?.symbol ?? budget.currency,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: barColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoriesTab extends ConsumerStatefulWidget {
  const _CategoriesTab({this.standalone = false});

  final bool standalone;

  @override
  ConsumerState<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<_CategoriesTab>
    with AutomaticKeepAliveClientMixin {
  CategoryType _type = CategoryType.expense;
  final _search = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<CategoryWithIcon?> _addCategory() => CategoryPage.open(
    context,
    type: _type,
    initialName: _search.text.trim(),
    openBudget: (item) {
      DefaultTabController.maybeOf(context)?.animateTo(_PlanTab.budgets.index);
      return BudgetPage.open(context, category: item);
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = _search.text.trim().toLowerCase();
    final categories = ref.watch(categoriesProvider(null));
    final byType = <CategoryType, List<CategoryWithIcon>>{};
    for (final item in categories.value ?? const <CategoryWithIcon>[]) {
      (byType[item.category.type] ??= []).add(item);
    }
    String tab(CategoryType type, String label) => categories.hasValue
        ? '${context.tr(label)} (${byType[type]?.length ?? 0})'
        : context.tr(label);

    final budgets = _type == CategoryType.expense
        ? ref.watch(activeBudgetsProvider).value
        : null;
    final currencies = _type == CategoryType.expense
        ? ref.watch(currenciesProvider).value
        : null;
    final units = {
      for (final unit in currencies ?? const <Currency>[]) unit.code: unit,
    };
    final budgetsByCategory = <int, List<Budget>>{};
    for (final budget in budgets ?? const <Budget>[]) {
      final id = budget.categoryId;
      if (id != null) (budgetsByCategory[id] ??= []).add(budget);
    }
    final visible = (byType[_type] ?? const <CategoryWithIcon>[])
        .where(
          (item) => item.category.displayName.toLowerCase().contains(query),
        )
        .toList();
    final list = ListView(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space16,
        bottom: AppDimensions.bottomNavigationClearance,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        FormTypeTabs(
          appearance: FormTypeTabsAppearance.standard,
          labels: {
            CategoryType.expense: tab(CategoryType.expense, 'Expense'),
            CategoryType.income: tab(CategoryType.income, 'Income'),
            CategoryType.asset: tab(CategoryType.asset, 'Assets'),
          },
          selected: _type,
          onSelected: (type) => setState(() => _type = type),
        ),
        const SizedBox(height: AppDimensions.space16),
        AppField.search(
          hint: context.tr('Search categories'),
          controller: _search,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppDimensions.space16),
        if (!widget.standalone) ...[
          FilledButton.icon(
            onPressed: _addCategory,
            icon: const Icon(PhosphorIconsRegular.plus),
            label: Text(context.tr('Add category')),
          ),
          const SizedBox(height: AppDimensions.space8),
        ],
        if (categories.hasError)
          ListTile(title: Text(context.tr('Could not load categories')))
        else if (!categories.hasValue)
          const Center(child: CircularProgressIndicator())
        else if (visible.isEmpty)
          ListTile(title: Text(context.tr('No matching categories')))
        else
          RaisedSurface(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.iconSize),
              side: AppSurface.edge(context.colors),
            ),
            child: Column(
              children: [
                for (final (index, item) in visible.indexed) ...[
                  if (index != 0) const Divider(height: 1),
                  _CategoryRow(
                    key: ValueKey(item.category.id),
                    item: item,
                    budgets: budgets == null
                        ? null
                        : budgetsByCategory[item.category.id] ?? const [],
                    currencies: units,
                  ),
                ],
              ],
            ),
          ),
      ].staggered(),
    );
    if (!widget.standalone) return list;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Categories')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          AddIconButton(
            tooltip: context.tr('Add category'),
            onPressed: _addCategory,
          ),
        ],
      ),
      body: SafeArea(child: list),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    super.key,
    required this.item,
    required this.budgets,
    required this.currencies,
  });

  final CategoryWithIcon item;
  // Null for read-only rows. An empty list allows setting the first budget.
  final List<Budget>? budgets;
  final Map<String, Currency> currencies;

  Widget _limit(BuildContext context, Budget budget, Currency unit) {
    final amount = formatBudgetAmount(
      budget.amountMinor,
      unit.minorUnit,
    ).replaceFirst(RegExp(r',0+$'), '');
    final label = switch (budget.period) {
      BudgetPeriod.weekly => 'Budget: {0}/wk',
      BudgetPeriod.monthly => 'Budget: {0}/mo',
      BudgetPeriod.yearly => 'Budget: {0}/yr',
    };
    final space = RegExp(r'[a-zA-Z]$').hasMatch(unit.symbol) ? ' ' : '';
    return MoneyText(
      context.tr(label, ['${unit.symbol}$space$amount']),
      symbol: unit.symbol,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
        fontFeatures: AppTypography.tabularFigures,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = item.category.displayName;
    final limits = budgets;
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space16,
        vertical: AppDimensions.space8 + AppDimensions.space4,
      ),
      child: Row(
        spacing: AppDimensions.space8 + AppDimensions.space4,
        children: [
          CategoryListBadge(item: item),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: context.text.labelLarge),
                for (final budget in limits ?? const <Budget>[])
                  if (currencies[budget.currency] case final unit?)
                    _limit(context, budget, unit),
              ],
            ),
          ),
          if (limits != null)
            Icon(
              PhosphorIconsRegular.caretRight,
              size: AppDimensions.space16,
              color: context.colors.onSurfaceVariant,
            ),
        ],
      ),
    );
    if (limits == null) return row;
    if (limits.length > 1) {
      return PopupMenuButton<Budget>(
        tooltip: context.tr('Edit budgets for {0}', [name]),
        onSelected: (budget) =>
            BudgetPage.open(context, category: item, budgetId: budget.id),
        itemBuilder: (context) => [
          for (final budget in limits)
            PopupMenuItem(
              value: budget,
              child: Text(
                '${budget.name} (${context.tr(budget.period.name)}, ${budget.currency}${budget.isCombined ? context.tr(' · Combined') : ''})',
              ),
            ),
        ],
        child: row,
      );
    }
    final budget = limits.firstOrNull;
    return Tooltip(
      message: budget == null
          ? context.tr('Set budget for {0}', [name])
          : context.tr('Edit budget for {0}', [name]),
      child: InkWell(
        onTap: () =>
            BudgetPage.open(context, category: item, budgetId: budget?.id),
        child: Pressable.feedback(pressedScale: 0.98, child: row),
      ),
    );
  }
}
