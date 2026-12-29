import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/features/settings/currency_page.dart';
import 'combined_cash_flow.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/target/target_page.dart';
import 'package:UangKu/widgets/section_heading.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/currency_filter.dart';
import 'package:UangKu/widgets/category_filter.dart';

import 'analytics_period.dart';
import 'chart_components.dart';

class AnalyticsScope {
  const AnalyticsScope(
    this.walletIds,
    this.categoryIds,
    this.budgetCategoryIds,
  );

  final Set<int> walletIds;
  final Set<int> categoryIds;
  final Set<int> budgetCategoryIds;
  bool get isEmpty => walletIds.isEmpty && categoryIds.isEmpty;
}

final analyticsScopeProvider = Provider.autoDispose
    .family<AnalyticsScope, ({Set<int> wallets, Set<int> categories})>((
      ref,
      selection,
    ) {
      final (:wallets, :categories) = selection;
      if (categories.isEmpty) {
        return AnalyticsScope(wallets, const {}, const {});
      }
      final tree = ref.watch(filterCategoriesProvider).value;
      final matches = tree?.matching(categories) ?? categories;
      // A child's spending also counts toward its ancestors' budgets.
      return AnalyticsScope(wallets, matches, {
        ...matches,
        if (tree != null)
          for (final id in categories) ...tree.ancestors(id),
      });
    });

// Reuse the database's grouped totals, including for multi-year views.
typedef _Range = ({DateTime start, DateTime end});

final _summaries = StreamProvider.autoDispose
    .family<
      List<List<PeriodSummary>>,
      ({AnalyticsPeriod period, DateTimeRange range, AnalyticsScope scope})
    >((ref, selection) {
      final (:period, :range, :scope) = selection;
      return ref
          .watch(transactionsDaoProvider)
          .watchSummaries(
            [
              for (final bucket in period.bucketsFor(range)) _dates(bucket),
              if (period != AnalyticsPeriod.custom)
                (start: period.shift(range.start, -1), end: range.start),
            ],
            walletIds: scope.walletIds,
            categoryIds: scope.categoryIds,
          );
    });

// Reuse per-entry conversions across rebuilds caused by unrelated feeds.
final _combined = Provider.autoDispose
    .family<
      AsyncValue<CombinedCashFlow>,
      ({
        AnalyticsPeriod period,
        DateTimeRange range,
        String master,
        AnalyticsScope scope,
      })
    >((ref, selection) {
      final (:period, :range, :master, :scope) = selection;
      final rates = ref.watch(rateBookProvider);
      final entries = ref.watch(
        transactionsProvider(
          TransactionFilter(
            from: period == AnalyticsPeriod.custom
                ? range.start
                : period.shift(range.start, -1),
            toExclusive: range.endExclusive,
            types: const {TxType.expense, TxType.income},
            walletIds: scope.walletIds,
            categoryIds: scope.categoryIds,
          ),
        ),
      );
      if (rates.hasError) return AsyncError(rates.error!, rates.stackTrace!);
      if (entries.hasError) {
        return AsyncError(entries.error!, entries.stackTrace!);
      }
      if (!rates.hasValue || !entries.hasValue) return const AsyncLoading();
      return AsyncData(
        CombinedCashFlow(
          ranges: period.bucketsFor(range),
          entries: entries.requireValue,
          rates: rates.requireValue,
          master: master,
        ),
      );
    });

final _categories = StreamProvider.autoDispose
    .family<List<CategoryTotal>, ({_Range dates, AnalyticsScope scope})>(
      (ref, filter) => ref
          .watch(transactionsDaoProvider)
          .watchTotalsByCategory(
            type: TxType.expense,
            from: filter.dates.start,
            toExclusive: filter.dates.end,
            walletIds: filter.scope.walletIds,
            categoryIds: filter.scope.categoryIds,
          ),
    );

final _rangeBudgets = StreamProvider.autoDispose
    .family<
      List<BudgetProgress>,
      ({_Range dates, BudgetPeriod period, AnalyticsScope scope})
    >(
      (ref, filter) => ref
          .watch(budgetsDaoProvider)
          .watchRangeProgress(
            from: filter.dates.start,
            toExclusive: filter.dates.end,
            period: filter.period,
            walletIds: filter.scope.walletIds,
            categoryIds: filter.scope.categoryIds,
          ),
    );

final _filteredBudgets = StreamProvider.autoDispose
    .family<List<Budget>, AnalyticsScope>(
      (ref, scope) => ref
          .watch(budgetsDaoProvider)
          .watchBudgets(
            walletIds: scope.walletIds,
            categoryIds: scope.budgetCategoryIds,
          ),
    );

AsyncValue<List<Budget>> _budgets(WidgetRef ref, AnalyticsScope scope) =>
    scope.isEmpty
    ? ref.watch(activeBudgetsProvider)
    : ref.watch(_filteredBudgets(scope));

typedef AnalyticsCurrencies = ({
  List<String> codes,
  String preferred,
  Set<String> missing,
  bool combine,
});

// Both the sheet and the quick currency buttons use the same options.
AnalyticsCurrencies analyticsCurrencies(
  WidgetRef ref,
  AnalyticsPeriod period,
  DateTimeRange? range,
  AnalyticsScope scope,
  String? currency,
) {
  final preferred = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
  final wallets =
      ref
          .watch(
            walletsWithIconProvider(const WalletFilter(includeArchived: true)),
          )
          .value ??
      const <WalletWithIcon>[];
  final budgets = _budgets(ref, scope).value ?? const <Budget>[];
  final feeds = range == null
      ? null
      : ref
            .watch(_summaries((period: period, range: range, scope: scope)))
            .value;
  final codes = {
    for (final item in wallets)
      if (scope.walletIds.isEmpty
          ? !item.wallet.isArchived || item.wallet.currency == currency
          : scope.walletIds.contains(item.wallet.id))
        item.wallet.currency,
    if (feeds != null)
      for (final feed in feeds.take(
        period == AnalyticsPeriod.custom ? feeds.length : feeds.length - 1,
      ))
        for (final total in feed) total.currency,
    if (scope.walletIds.isEmpty)
      for (final budget in budgets) budget.currency,
  }.toList();
  if (codes.isEmpty) codes.add(preferred);
  final rates = ref.watch(rateBookProvider);
  final foreign = codes.where((code) => code != preferred);
  final missing = {
    for (final code in foreign)
      if (rates.value?.rate(code, preferred) == null) code,
  };
  final combine =
      missing.isEmpty &&
      (foreign.isNotEmpty ||
          budgets.any((b) => b.isCombined && b.currency == preferred));
  return (
    codes: codes,
    preferred: preferred,
    missing: missing,
    combine: combine,
  );
}

class ChartInsights extends ConsumerWidget {
  const ChartInsights({
    super.key,
    required this.period,
    required this.range,
    required this.currencies,
    required this.currencyCode,
    required this.options,
    required this.scope,
    required this.onCurrencyChanged,
  });

  final AnalyticsPeriod period;
  final DateTimeRange range;
  final Map<String, Currency> currencies;
  final String? currencyCode;
  final AnalyticsCurrencies options;
  final AnalyticsScope scope;
  final ValueChanged<String?> onCurrencyChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ranges = period.bucketsFor(range);
    final summaries = ref.watch(
      _summaries((period: period, range: range, scope: scope)),
    );
    if (summaries.hasError || ref.watch(currenciesProvider).hasError) {
      return ChartNotice(context.tr('Could not load analytics.'));
    }
    if (!summaries.hasValue || currencies.isEmpty) {
      return ChartNotice(context.tr('Loading analytics…'));
    }
    final feeds = summaries.requireValue.take(ranges.length);
    final (:preferred, :codes, :missing, :combine) = options;
    final rates = ref.watch(rateBookProvider);
    final foreign = codes.where((code) => code != preferred);
    final selected = currencyCode;
    final showHeadings = selected == null && codes.length > 1;
    CombinedCashFlow? converted;
    if (combine && selected == null && currencies.containsKey(preferred)) {
      final combined = ref.watch(
        _combined((
          period: period,
          range: range,
          master: preferred,
          scope: scope,
        )),
      );
      if (combined.hasError) {
        return ChartNotice(context.tr('Could not load combined spending.'));
      }
      if (!combined.hasValue) {
        return ChartNotice(context.tr('Loading analytics…'));
      }
      converted = combined.requireValue;
    }
    final previous = period == AnalyticsPeriod.custom
        ? null
        : summaries.requireValue.last;
    final buckets = [
      for (final feed in feeds) {for (final row in feed) row.currency: row},
    ];

    return SingleChildScrollView(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space8,
        bottom: AppDimensions.bottomNavigationClearance,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: [
          if (codes.length > 1 || combine)
            CurrencyFilter(
              allLabel: combine ? context.tr('Combined') : context.tr('All'),
              codes: codes,
              selected: selected,
              onChanged: onCurrencyChanged,
            ),
          if (rates.hasError && foreign.isNotEmpty)
            Text(context.tr('Could not load exchange rates.'))
          else if (missing.isNotEmpty && rates.hasValue)
            MissingRates(codes: missing, master: preferred)
          else if (converted != null && converted.missing.isNotEmpty)
            MissingRates(codes: converted.missing, master: preferred),
          if (converted != null && converted.missing.isEmpty) ...[
            Text(
              context.tr('≈ Combined in {0} · saved exchange rates', [
                preferred,
              ]),
              style: _caption(context),
            ),
            _CurrencyInsights(
              key: ValueKey(('combined', preferred)),
              scope: scope,
              unit: currencies[preferred]!,
              showHeading: false,
              period: period,
              range: range,
              ranges: ranges,
              totals: converted.totals,
              previous: converted.previous,
              converted: converted,
            ),
          ] else
            for (final code in selected == null ? codes : [selected])
              if (currencies[code] case final unit?)
                _CurrencyInsights(
                  key: ValueKey(code),
                  scope: scope,
                  unit: unit,
                  showHeading: showHeadings,
                  period: period,
                  range: range,
                  ranges: ranges,
                  totals: [
                    for (final bucket in buckets)
                      bucket[code] ??
                          PeriodSummary(
                            currency: code,
                            incomeMinor: 0,
                            expenseMinor: 0,
                          ),
                  ],
                  previous: previous
                      ?.where((row) => row.currency == code)
                      .firstOrNull
                      ?.expenseMinor,
                )
              else
                ChartNotice(context.tr('Currency {0} unavailable.', [code])),
        ],
      ),
    );
  }
}

_Range _dates(DateTimeRange value) =>
    (start: value.start, end: value.endExclusive);

class _CurrencyInsights extends StatefulWidget {
  const _CurrencyInsights({
    super.key,
    required this.scope,
    required this.unit,
    required this.showHeading,
    this.converted,
    required this.period,
    required this.range,
    required this.ranges,
    required this.totals,
    required this.previous,
  });

  final Currency unit;
  final AnalyticsScope scope;
  final bool showHeading;
  final CombinedCashFlow? converted;
  final AnalyticsPeriod period;
  final DateTimeRange range;
  final List<DateTimeRange> ranges;
  final List<PeriodSummary> totals;
  final int? previous;

  @override
  State<_CurrencyInsights> createState() => _CurrencyInsightsState();
}

class _CurrencyInsightsState extends State<_CurrencyInsights> {
  int? _selection;

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final period = widget.period;
    final range = widget.range;
    final custom = period == AnalyticsPeriod.custom;
    final today = DateUtils.dateOnly(DateTime.now());
    final currentIndex = widget.ranges.indexWhere(
      (bucket) => !today.isBefore(bucket.start) && !today.isAfter(bucket.end),
    );
    final selected =
        _selection ??
        (currentIndex < 0 ? widget.ranges.length - 1 : currentIndex);
    final current = PeriodSummary(
      currency: unit.code,
      incomeMinor: widget.totals.fold(0, (sum, item) => sum + item.incomeMinor),
      expenseMinor: widget.totals.fold(
        0,
        (sum, item) => sum + item.expenseMinor,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space16,
      children: [
        if (widget.showHeading)
          CurrencyHeading(code: unit.code, name: unit.displayName),
        _CashFlow(
          unit: unit,
          label: custom ? range.durationLabel : null,
          current: current,
          previous: widget.previous,
          previousLabel: period.label(period.shift(range.start, -1)),
        ),
        _SpendingTrend(
          unit: unit,
          period: period,
          ranges: widget.ranges,
          totals: widget.totals,
          selected: selected,
          average:
              (current.expenseMinor /
                      (custom
                          ? range.dayCount
                          : period.daysThrough(range.start, today)))
                  .round(),
          showSelection: _selection != null,
          onSelect: (i) =>
              setState(() => _selection = _selection == i ? null : i),
        ),
        if (custom)
          _PeriodBudget(
            scope: widget.scope,
            range: range,
            unit: unit,
            combined: widget.converted != null,
          )
        else
          _BudgetProgress(
            scope: widget.scope,
            combined: widget.converted != null,
            period: period,
            unit: unit,
            dates: _dates(range),
            historical: range.start != period.startOf(today),
          ),
        if (widget.converted case final data? when current.expenseMinor > 0)
          _CurrencySpending(data.byCurrency, current.expenseMinor, unit),
        _TopCategories(
          scope: widget.scope,
          converted: widget.converted?.categories,
          range: _dates(range),
          unit: unit,
          spending: current.expenseMinor,
        ),
      ].staggered(),
    );
  }
}

TextStyle? _caption(BuildContext context) =>
    context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant);

Widget _between(Widget start, Widget end) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  runSpacing: AppDimensions.space4,
  spacing: AppDimensions.space8,
  children: [start, end],
);

Widget _money(
  BuildContext context,
  String text, {
  Color? color,
  bool large = false,
}) => Align(
  alignment: AlignmentDirectional.centerStart,
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: MoneyText(
      text,
      maxLines: 1,
      style: (large ? context.text.displaySmall : context.text.titleMedium)
          ?.copyWith(color: color, fontFeatures: AppTypography.tabularFigures),
    ),
  ),
);

class _CashFlow extends StatelessWidget {
  const _CashFlow({
    required this.unit,
    required this.label,
    required this.current,
    required this.previous,
    required this.previousLabel,
  });

  final Currency unit;
  final String? label;
  final PeriodSummary current;
  final int? previous;
  final String previousLabel;

  Widget _change(BuildContext context, int before) {
    final difference = current.expenseMinor - before;
    final percent = (difference.abs() * 100 / before).round();
    final amount = percent == 0 ? '<1%' : '$percent%';
    final text = difference == 0
        ? context.tr('Same spending')
        : context.tr('{0} {1} spent', [
            amount,
            difference < 0 ? context.tr('less') : context.tr('more'),
          ]);
    final pair = difference < 0
        ? context.extra.success
        : difference > 0
        ? context.extra.warning
        : context.extra.aqua;
    return Tooltip(
      message: context.tr('Compared with {0}', [previousLabel]),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: pair.container,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space8,
            vertical: AppDimensions.space4,
          ),
          child: Text(
            text,
            style: context.text.labelSmall?.copyWith(
              color: pair.onContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final net = current.netMinor;
    Widget metric(String label, int value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppDimensions.space4,
        children: [
          Text(label, style: _caption(context)),
          _money(context, chartMoney(value, unit)),
        ],
      ),
    );
    final heading = Text(
      label == null
          ? context.tr('Net cash flow')
          : context.tr('Net cash flow ({0})', [label]),
      style: context.text.labelMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _between(
            heading,
            previous != null && previous! > 0
                ? _change(context, previous!)
                : Icon(
                    net < 0
                        ? PhosphorIconsRegular.trendDown
                        : PhosphorIconsRegular.trendUp,
                    color: context.colors.onSurfaceVariant,
                  ),
          ),
          const SizedBox(height: AppDimensions.space8),
          _money(
            context,
            chartMoney(net, unit, showPlus: true),
            large: true,
            color: net < 0
                ? context.extra.error.foreground
                : net > 0
                ? context.extra.success.foreground
                : context.colors.onSurface,
          ),
          const Divider(height: AppDimensions.space32),
          Row(
            spacing: AppDimensions.space16,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              metric(context.tr('Total income'), current.incomeMinor),
              metric(context.tr('Total expenses'), current.expenseMinor),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpendingTrend extends StatelessWidget {
  const _SpendingTrend({
    required this.unit,
    required this.period,
    required this.ranges,
    required this.totals,
    required this.selected,
    required this.average,
    required this.showSelection,
    required this.onSelect,
  });

  final Currency unit;
  final AnalyticsPeriod period;
  final List<DateTimeRange> ranges;
  final List<PeriodSummary> totals;
  final int selected;
  final int average;
  final bool showSelection;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final peak = totals.fold(
      0,
      (value, item) => math.max(value, item.expenseMinor),
    );
    final active = context.colors.brightness == Brightness.dark
        ? context.colors.primary
        : context.extra.primaryAction;
    final muted = Color.lerp(context.colors.primaryContainer, active, .63)!;
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: [
          _between(
            Text(context.tr('Spending trend'), style: context.text.titleMedium),
            MoneyText(
              context.tr('Avg {0}/day', [chartMoney(average, unit)]),
              symbol: unit.symbol,
              style: _caption(context),
            ),
          ),
          Row(
            children: [
              for (var index = 0; index < totals.length; index++)
                Expanded(child: _column(context, index, peak, active, muted)),
            ],
          ),
          if (peak == 0 && !showSelection)
            Text(
              period == AnalyticsPeriod.custom
                  ? context.tr('No spending in this range.')
                  : context.tr('No spending this {0}.', [
                      context.tr(period.name),
                    ]),
              style: _caption(context),
              textAlign: TextAlign.center,
            ),
          if (showSelection)
            MoneyText(
              context.tr('{0} · {1} spent', [
                calendarRangeLabel(ranges[selected]),
                chartMoney(totals[selected].expenseMinor, unit),
              ]),
              symbol: unit.symbol,
              style: _caption(context),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  Widget _column(
    BuildContext context,
    int index,
    int peak,
    Color active,
    Color muted,
  ) {
    final height = peak == 0
        ? AppDimensions.space32
        : AppDimensions.space32 * 3;
    final item = totals[index];
    final range = ranges[index];
    final custom = period == AnalyticsPeriod.custom;
    final label = calendarRangeLabel(range);
    final isSelected = index == selected;
    final description = context.tr('{0}, {1} spent', [
      label,
      chartMoney(item.expenseMinor, unit),
    ]);
    return Semantics(
      selected: isSelected,
      button: true,
      label: description,
      child: Tooltip(
        message: description,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: AppDimensions.controlRadius,
          onTap: () => onSelect(index),
          child: ExcludeSemantics(
            child: Column(
              spacing: AppDimensions.space8,
              children: [
                SizedBox(
                  height: height,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: custom ? .72 : .6,
                      child: AnimatedContainer(
                        duration: AppMotion.transitionFor(context),
                        curve: Curves.easeOutCubic,
                        height: item.expenseMinor == 0
                            ? 1
                            : math.max(
                                AppDimensions.space4,
                                height * item.expenseMinor / peak,
                              ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? active
                              : item.expenseMinor == 0
                              ? context.colors.outlineVariant
                              : muted,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(AppDimensions.space8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    period.bucketLabel(range, last: index == ranges.length - 1),
                    textAlign: TextAlign.center,
                    style: context.text.labelSmall?.copyWith(
                      color: isSelected
                          ? active
                          : context.colors.onSurfaceVariant,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _bar(BuildContext context, double value, Color color, String label) =>
    LinearProgressIndicator(
      value: value.clamp(0, 1),
      minHeight: AppDimensions.space8,
      borderRadius: AppDimensions.controlRadius,
      backgroundColor: context.colors.surfaceContainerHighest,
      color: color,
      semanticsLabel: label,
    );

void _openBudgets(BuildContext context, String currency) => Navigator.of(
  context,
  rootNavigator: true,
).push(AppRoute.slideUp<void>(TargetPage.budgets(initialCurrency: currency)));

class _PeriodBudget extends ConsumerWidget {
  const _PeriodBudget({
    required this.scope,
    required this.range,
    required this.unit,
    required this.combined,
  });
  final bool combined;
  final AnalyticsScope scope;

  final DateTimeRange range;
  final Currency unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = _budgets(ref, scope);
    final items =
        feed.value
            ?.where(
              (item) =>
                  item.currency == unit.code && item.isCombined == combined,
            )
            .toList() ??
        const <Budget>[];
    final subtitle = feed.hasError
        ? context.tr('Could not load budgets.')
        : !feed.hasValue
        ? context.tr('Loading budgets…')
        : items.isEmpty
        ? context.tr('No active budgets in {0}.', [unit.code])
        : context.tr('Prorated for {0}', [range.durationLabel]);
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space8,
        children: [
          _between(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Period budget'),
                  style: context.text.titleMedium,
                ),
                Text(subtitle, style: _caption(context)),
              ],
            ),
            SectionAction(
              label: context.tr('Budgets'),
              onPressed: () => _openBudgets(context, unit.code),
            ),
          ),
          for (final item in items)
            _between(
              Text(item.name, style: context.text.bodyMedium),
              MoneyText(
                chartMoney(
                  range.proratedLimit(
                    item.amountMinor,
                    item.period,
                    item.startDay,
                  ),
                  unit,
                ),
                style: context.text.labelMedium?.copyWith(
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BudgetProgress extends ConsumerWidget {
  const _BudgetProgress({
    required this.scope,
    required this.period,
    required this.unit,
    required this.dates,
    required this.historical,
    required this.combined,
  });

  final AnalyticsPeriod period;
  final Currency unit;
  final _Range dates;
  final bool historical, combined;
  final AnalyticsScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = ref.watch(
      _rangeBudgets((dates: dates, period: period.budgetPeriod!, scope: scope)),
    );
    final applicable = scope.isEmpty
        ? null
        : _budgets(ref, scope).value?.map((b) => b.id).toSet() ?? <int>{};
    final items =
        budgets.value
            ?.where(
              (item) =>
                  (applicable == null || applicable.contains(item.budgetId)) &&
                  item.currency == unit.code &&
                  item.isCombined == combined,
            )
            .toList() ??
        const <BudgetProgress>[];
    final title = context.tr(items.length > 1 ? '{0} budgets' : '{0} budget', [
      period.budgetLabel,
    ]);
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space8,
        children: [
          if (items.length != 1 || budgets.hasError)
            Text(title, style: context.text.titleMedium),
          if (budgets.hasError)
            Text(context.tr('Could not load budgets.'))
          else if (!budgets.hasValue)
            Text(context.tr('Loading budgets…'))
          else if (items.isEmpty)
            _between(
              Text(
                context.tr('No {0} budget in {1}.', [
                  period.budgetLabel.toLowerCase(),
                  unit.code,
                ]),
                style: _caption(context),
              ),
              SectionAction(
                label: context.tr('Budgets'),
                onPressed: () => _openBudgets(context, unit.code),
              ),
            )
          else
            for (final item in items)
              _row(context, item, items.length == 1 ? title : null),
          if (!scope.isEmpty && items.isNotEmpty)
            Text(
              context.tr('Filtered spending against full budget limits.'),
              style: _caption(context),
            )
          else if (historical && items.isNotEmpty)
            Text(
              context.tr('Compared with current budget limits.'),
              style: _caption(context),
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, BudgetProgress item, String? title) {
    if (item.missingRates.isNotEmpty) {
      return MissingRates(codes: item.missingRates, master: item.currency);
    }
    final scoped =
        item.isCombined ||
        item.categoryId != null ||
        item.walletIds != null ||
        item.walletId != null;
    final label = item.name;
    final over = item.remainingMinor < 0;
    final left = chartMoney(item.remainingMinor.abs(), unit);
    final color = switch (item.status) {
      'over' => context.extra.error.foreground,
      'warning' => context.extra.warning.foreground,
      _ => context.colors.primary,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        _between(
          Text(
            title ?? label,
            style: title == null
                ? context.text.labelMedium
                : context.text.titleMedium,
          ),
          MoneyText(
            '${chartMoney(item.spentMinor, unit)} / ${chartMoney(item.budgetMinor, unit)}',
            symbol: unit.symbol,
            style: context.text.labelMedium?.copyWith(
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ),
        if (title != null && scoped) Text(label, style: _caption(context)),
        _bar(context, item.spentMinor / item.budgetMinor, color, label),
        if (scope.isEmpty || over)
          Text.rich(
            TextSpan(
              children: [
                moneySpan(
                  context,
                  left,
                  style: context.text.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: over
                        ? context.extra.error.foreground
                        : context.colors.onSurface,
                  ),
                ),
                TextSpan(
                  text: over
                      ? context.tr(' over budget')
                      : historical
                      ? context.tr(' under budget')
                      : context.tr(' left to spend'),
                ),
              ],
            ),
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _TopCategories extends ConsumerWidget {
  final List<CategoryTotal>? converted;
  const _TopCategories({
    required this.scope,
    this.converted,
    required this.range,
    required this.unit,
    required this.spending,
  });

  final _Range range;
  final Currency unit;
  final int spending;
  final AnalyticsScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = converted == null
        ? ref.watch(_categories((dates: range, scope: scope)))
        : AsyncData(converted!);
    final items =
        result.value?.where((item) => item.currency == unit.code).toList() ??
        const <CategoryTotal>[];
    final colors = [
      context.colors.primary,
      context.extra.warning.foreground,
      context.extra.success.foreground,
      context.extra.lavender.foreground,
      context.extra.rose.foreground,
    ];
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: [
          _between(
            Text(context.tr('Top categories'), style: context.text.titleMedium),
            Text(
              items.isEmpty
                  ? ''
                  : items.length == 1
                  ? context.tr('1 category')
                  : context.tr('{0} categories', [items.length]),
              style: _caption(context),
            ),
          ),
          if (result.hasError)
            Text(context.tr('Could not load category spending.'))
          else if (!result.hasValue)
            Text(context.tr('Loading category spending…'))
          else if (spending == 0 || items.isEmpty)
            Text(
              context.tr('No spending in this period.'),
              style: _caption(context),
            )
          else
            for (final (i, item) in items.take(colors.length).indexed)
              _category(context, item, colors[i]),
        ],
      ),
    );
  }

  Widget _category(BuildContext context, CategoryTotal item, Color color) {
    final share = item.totalMinor / spending;
    final name =
        categoryDisplayName(
          item.categoryName,
          CategoryType.expense,
          sortOrder: item.categorySortOrder,
        ) ??
        context.tr('Uncategorized');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        _between(
          Text(name, style: context.text.bodyMedium),
          MoneyText(
            '${chartMoney(item.totalMinor, unit)} (${(share * 100).round()}%)',
            symbol: unit.symbol,
            style: context.text.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ),
        _bar(context, share, color, name),
      ],
    );
  }
}

class _CurrencySpending extends StatelessWidget {
  const _CurrencySpending(this.values, this.total, this.unit);
  final Map<String, int> values;
  final int total;
  final Currency unit;
  @override
  Widget build(BuildContext context) {
    final items = values.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ChartSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space8,
        children: [
          Text(
            context.tr('Spending by currency'),
            style: context.text.titleMedium,
          ),
          for (final row in items) ...[
            _between(
              Text(row.key),
              MoneyText(
                '${chartMoney(row.value, unit)} · ${(row.value * 100 / total).round()}%',
                style: context.text.labelMedium,
              ),
            ),
            _bar(context, row.value / total, context.colors.primary, row.key),
          ],
        ],
      ),
    );
  }
}
