import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_filter.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/main_header.dart';
import 'package:UangKu/widgets/multi_select_filter_sheet.dart';
import 'package:UangKu/widgets/picker_sheet.dart';

import 'analytics_period.dart';
import 'analytics_picker.dart';
import 'chart_calendar.dart';
import 'chart_components.dart';
import 'chart_insights.dart';

typedef _AnalyticsFilter = ({
  String? currency,
  Set<int> walletIds,
  Set<int> categoryIds,
});

class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  var _period = AnalyticsPeriod.month;
  final _ranges = <AnalyticsPeriod, DateTimeRange>{};
  late DateTime _calendarDay = DateUtils.dateOnly(DateTime.now());
  String? _currency;
  bool _pickedCurrency = false;
  Set<int> _walletIds = const {};
  Set<int> _categoryIds = const {};

  Future<void> _chooseFilters(
    DateTimeRange? range,
    String? currency,
    AnalyticsCurrencies options,
  ) async {
    final result = await showPickerSheet<_AnalyticsFilter>(
      context: context,
      useRootNavigator: true,
      compactMaxFraction: .9,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final wallets = ref
              .watch(
                walletsWithIconProvider(
                  const WalletFilter(includeArchived: true),
                ),
              )
              .value;
          final codes = {
            ...options.codes,
            for (final item in wallets ?? const <WalletWithIcon>[])
              item.wallet.currency,
            for (final budget
                in ref.watch(activeBudgetsProvider).value ?? const <Budget>[])
              budget.currency,
          };
          final showCurrency = codes.length > 1;
          return MultiSelectFilterSheet<String, _AnalyticsFilter>(
            title: context.tr('Filter analytics'),
            minimal: true,
            typeLabel: context.tr('Currency'),
            allTypesLabel: context.tr('All currencies'),
            typeOptions: {
              if (showCurrency)
                for (final code in codes) code: code,
            },
            walletGroup: (wallet) => wallet.currency,
            initialTypes: {if (showCurrency) ?currency},
            initialWallets: _walletIds,
            initialCategories: _categoryIds,
            createFilter: (codes, ids, categories, _, _) => (
              currency: codes.firstOrNull,
              categoryIds: categories.isEmpty
                  ? const <int>{}
                  : Set<int>.unmodifiable(categories),
              walletIds: ids.isEmpty
                  ? const <int>{}
                  : Set<int>.unmodifiable(ids),
            ),
            resultLabel: (ref, draft) {
              if (range == null || wallets == null) return null;
              final categoryIds =
                  ref
                      .watch(filterCategoriesProvider)
                      .value
                      ?.matching(draft.categoryIds) ??
                  draft.categoryIds;
              final ids = draft.currency == null
                  ? draft.walletIds
                  : {
                      for (final item in wallets)
                        if (item.wallet.currency == draft.currency &&
                            (draft.walletIds.isEmpty ||
                                draft.walletIds.contains(item.wallet.id)))
                          item.wallet.id,
                    };
              final count = draft.currency != null && ids.isEmpty
                  ? 0
                  : ref
                        .watch(
                          transactionCountProvider(
                            TransactionFilter(
                              from: range.start,
                              toExclusive: range.endExclusive,
                              walletIds: ids,
                              categoryIds: categoryIds,
                              types: const {TxType.expense, TxType.income},
                            ),
                          ),
                        )
                        .value;
              if (count == null) return null;
              return count == 1
                  ? context.tr('Show 1 transaction')
                  : context.tr('Show {0} transactions', [count]);
            },
          );
        },
      ),
    );
    if (mounted && result != null) {
      setState(() {
        _walletIds = result.walletIds;
        _categoryIds = result.categoryIds;
        _currency = result.currency;
        _pickedCurrency = true;
      });
    }
  }

  void _openCalendar(Map<String, Currency> currencies) {
    Navigator.of(context, rootNavigator: true).push(
      AppRoute.slideUp<void>(
        Scaffold(
          appBar: AppBar(title: Text(tr('Calendar'))),
          body: SafeArea(
            child: StatefulBuilder(
              builder: (context, update) => ChartCalendar(
                day: _calendarDay,
                currencies: currencies,
                onDayChanged: (day) => update(() => _calendarDay = day),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final range =
        _ranges[_period] ??
        (_period == AnalyticsPeriod.custom
            ? null
            : _period.rangeStartingAt(_period.startOf(today)));
    final currencies = <String, Currency>{
      for (final unit
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        unit.code: unit,
    };
    final scope = ref.watch(
      analyticsScopeProvider((wallets: _walletIds, categories: _categoryIds)),
    );
    final options = analyticsCurrencies(ref, _period, range, scope, _currency);
    final selected = _pickedCurrency
        ? (options.codes.contains(_currency) ? _currency : null)
        : !options.combine &&
              options.codes.length > 1 &&
              options.codes.contains(options.preferred)
        ? options.preferred
        : null;
    final filtered = !scope.isEmpty || selected != null;
    final colors = context.colors;
    return Scaffold(
      appBar: MainHeader(
        title: context.tr('Analytics'),
        actions: [
          IconButton(
            tooltip: context.tr('Calendar'),
            onPressed: () => _openCalendar(currencies),
            icon: const Icon(PhosphorIconsRegular.calendarBlank),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space8,
                bottom: AppDimensions.space8,
              ),
              child: Reveal(
                child: FormTypeTabs(
                  labels: {
                    AnalyticsPeriod.week: context.tr('Week'),
                    AnalyticsPeriod.month: context.tr('Month'),
                    AnalyticsPeriod.year: context.tr('Year'),
                    AnalyticsPeriod.custom: context.tr('Custom'),
                  },
                  selected: _period,
                  onSelected: (period) => setState(() => _period = period),
                ),
              ),
            ),
            Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                bottom: AppDimensions.space8,
              ),
              child: Reveal(
                child: Row(
                  spacing: AppDimensions.space8,
                  children: [
                    Expanded(
                      child: AnalyticsPicker(
                        period: _period,
                        range: range,
                        onChanged: (value) =>
                            setState(() => _ranges[_period] = value),
                      ),
                    ),
                    RaisedSurface(
                      color: filtered
                          ? colors.primaryContainer
                          : colors.surface,
                      shape: CircleBorder(
                        side: BorderSide(
                          color: filtered
                              ? colors.primary
                              : colors.outlineVariant,
                        ),
                      ),
                      child: SizedBox.square(
                        dimension: AppDimensions.touchTarget,
                        child: IconButton(
                          tooltip: context.tr('Filter analytics'),
                          onPressed: () =>
                              _chooseFilters(range, selected, options),
                          isSelected: filtered,
                          color: filtered
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                          icon: const Icon(PhosphorIconsRegular.funnel),
                          selectedIcon: const Icon(PhosphorIconsFill.funnel),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (range == null)
              ChartNotice(
                context.tr(
                  'Choose a start and end date to see your analytics.',
                ),
              )
            else
              Expanded(
                child: ChartInsights(
                  key: ValueKey((_period, range)),
                  range: range,
                  period: _period,
                  currencyCode: selected,
                  options: options,
                  scope: scope,
                  currencies: currencies,
                  onCurrencyChanged: (code) => setState(() {
                    _pickedCurrency = true;
                    _currency = code;
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
