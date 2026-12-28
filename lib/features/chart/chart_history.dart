import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/filtered_list_scaffold.dart';
import 'package:UangKu/widgets/multi_select_filter_sheet.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/reveal.dart';

import 'chart_components.dart';
import 'chart_transactions.dart';

enum HistoryType {
  expense('Expense', TxType.expense),
  income('Income', TxType.income),
  transfer('Transfer', TxType.transfer),
  loans('Debt & IOU', null);

  const HistoryType(this._label, this.type);
  final String _label;
  String get label => tr(_label);
  final TxType? type;
}

class ChartHistoryFilter {
  ChartHistoryFilter({int? walletId, this.dates, TxType? type})
    : walletIds = {?walletId},
      types = {
        if (type != null)
          HistoryType.values.firstWhere((item) => item.type == type),
      },
      months = const {};

  ChartHistoryFilter.selection({
    required Set<int> walletIds,
    required Set<HistoryType> types,
    required Set<DateTime> months,
    this.dates,
  }) : walletIds = Set.unmodifiable(walletIds),
       types = Set.unmodifiable(types),
       months = Set.unmodifiable(months);

  final Set<int> walletIds;
  final Set<HistoryType> types;
  final Set<DateTime> months;
  final DateTimeRange? dates;

  int? get walletId => walletIds.length == 1 ? walletIds.single : null;

  bool includesOpening(WalletOpening opening) {
    if (types.isNotEmpty) return false;
    if (walletIds.isNotEmpty && !walletIds.contains(opening.wallet.id)) {
      return false;
    }
    final time = opening.time;
    if (months.isNotEmpty &&
        !months.contains(DateTime(time.year, time.month))) {
      return false;
    }
    final range = dates;
    if (range == null) return true;
    final day = DateUtils.dateOnly(time);
    return !day.isBefore(DateUtils.dateOnly(range.start)) &&
        !day.isAfter(DateUtils.dateOnly(range.end));
  }

  bool get active =>
      walletIds.isNotEmpty ||
      dates != null ||
      months.isNotEmpty ||
      types.isNotEmpty;

  TransactionFilter get query {
    final flows = {for (final item in types) ?item.type};
    final start = dates?.start;
    final end = dates?.end;
    return TransactionFilter(
      walletId: walletId,
      walletIds: walletIds.length > 1 ? walletIds : const {},
      types: flows,
      includeLoans: types.contains(HistoryType.loans),
      months: months,
      from: start == null ? null : DateUtils.dateOnly(start),
      toExclusive: end == null
          ? null
          : DateTime(end.year, end.month, end.day + 1),
    );
  }

  String label(Map<int, String> walletNames) {
    final parts = [
      if (walletId case final id?)
        walletNames[id] ?? tr('Selected wallet')
      else if (walletIds.isNotEmpty)
        tr('{0} wallets', [walletIds.length]),
      for (final type in types) type.label,
      if (months.length == 1)
        DateFormat.yMMMM(appLocaleName).format(months.single)
      else if (months.length > 1)
        tr('{0} months', [months.length]),
      if (dates case final dates?) _dateRangeLabel(dates),
    ];
    return parts.join(' · ');
  }
}

// Use one adjustment stream for all wallets, including archived wallets.
final _openingsProvider = Provider.autoDispose<List<WalletOpening>>((ref) {
  final wallets = ref
      .watch(walletsWithIconProvider(const WalletFilter(includeArchived: true)))
      .value;
  final adjustments = ref.watch(walletReconciliationsProvider(null)).value;
  if (wallets == null || adjustments == null) return const [];
  final byWallet = <int, List<WalletReconciliation>>{};
  for (final entry in adjustments) {
    (byWallet[entry.walletId] ??= []).add(entry);
  }
  return [
    for (final item in wallets)
      ?WalletOpening.from(item.wallet, byWallet[item.wallet.id] ?? const []),
  ];
});

final _historyCountProvider = StreamProvider.autoDispose
    .family<int, TransactionFilter>(
      (ref, query) => ref
          .watch(transactionsDaoProvider)
          .watchHistoryCount(
            from: query.from,
            toExclusive: query.toExclusive,
            walletId: query.walletId,
            walletIds: query.walletIds,
            types: query.types,
            includeLoans: query.includeLoans,
            months: query.months,
          ),
    );

class TransactionHistoryPage extends ConsumerStatefulWidget {
  const TransactionHistoryPage({super.key, this.initialWalletId});

  final int? initialWalletId;

  @override
  ConsumerState<TransactionHistoryPage> createState() =>
      _TransactionHistoryPageState();
}

class _TransactionHistoryPageState
    extends ConsumerState<TransactionHistoryPage> {
  late var _filter = ChartHistoryFilter(walletId: widget.initialWalletId);

  @override
  Widget build(BuildContext context) => ChartHistory(
    filter: _filter,
    currencies: {
      for (final currency
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        currency.code: currency,
    },
    onFilterChanged: (filter) => setState(() => _filter = filter),
  );
}

class ChartHistory extends ConsumerWidget {
  const ChartHistory({
    super.key,
    required this.filter,
    required this.currencies,
    required this.onFilterChanged,
  });

  final ChartHistoryFilter filter;
  final Map<String, Currency> currencies;
  final ValueChanged<ChartHistoryFilter> onFilterChanged;

  Future<void> _chooseFilters(BuildContext context) async {
    final updated = await showPickerSheet<ChartHistoryFilter>(
      context: context,
      useRootNavigator: true,
      compactMaxFraction: .9,
      builder: (context) => Consumer(
        builder: (context, ref, _) =>
            MultiSelectFilterSheet<HistoryType, ChartHistoryFilter>(
              title: context.tr('Filter transactions'),
              minimal: true,
              typeLabel: context.tr('Transaction type'),
              typeOptions: {
                for (final type in HistoryType.values) type: type.label,
              },
              monthOptions: [
                ...?ref.watch(transactionMonthsProvider).value,
                for (final opening in ref.watch(_openingsProvider))
                  opening.time,
              ],
              monthHint: context.tr('Choose months by transaction date.'),
              initialTypes: filter.types,
              initialWallets: filter.walletIds,
              initialMonths: filter.months,
              initialRange: filter.dates,
              createFilter: (types, wallets, months, range) =>
                  ChartHistoryFilter.selection(
                    types: types,
                    walletIds: wallets,
                    months: months,
                    dates: range,
                  ),
              resultLabel: (ref, draft) {
                final count = ref
                    .watch(_historyCountProvider(draft.query))
                    .value;
                if (count == null) return null;
                final openings = ref
                    .watch(_openingsProvider)
                    .where(draft.includesOpening)
                    .length;
                if (openings > 0) {
                  final total = count + openings;
                  return total == 1
                      ? context.tr('Show 1 entry')
                      : context.tr('Show {0} entries', [total]);
                }
                return count == 1
                    ? context.tr('Show 1 transaction')
                    : context.tr('Show {0} transactions', [count]);
              },
            ),
      ),
    );
    if (context.mounted && updated != null) onFilterChanged(updated);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = filter.query;
    final feed = ref.watch(transactionsProvider(query));
    final entries = feed.value ?? const <TransactionListItem>[];
    final openings = ref
        .watch(_openingsProvider)
        .where(filter.includesOpening)
        .where((opening) => currencies.containsKey(opening.wallet.currency))
        .toList();
    final wallets = ref.watch(
      walletsWithIconProvider(const WalletFilter(includeArchived: true)),
    );
    final walletNames = {
      for (final item in wallets.value ?? const <WalletWithIcon>[])
        item.wallet.id: item.wallet.name,
    };

    final selectedWallet = wallets.value
        ?.where((item) => item.wallet.id == query.walletId)
        .firstOrNull;
    return FilteredListScaffold(
      title: context.tr('History'),
      filterTooltip: context.tr('Filter transactions'),
      filtered: filter.active,
      onFilter: () => _chooseFilters(context),
      child: CustomScrollView(
        key: PageStorageKey(('chart-history', query)),
        slivers: [
          SliverToBoxAdapter(
            child: Reveal(
              child: TransactionSummary(
                entries: feed.hasError ? null : feed.value,
                currencies: currencies,
                walletId: query.walletId,
                walletIds: query.walletIds,
                emptyCurrency: selectedWallet?.wallet.currency,
                filters: filter.label(walletNames),
              ),
            ),
          ),
          DecoratedSliver(
            decoration: BoxDecoration(
              color: context.theme.scaffoldBackgroundColor,
              borderRadius: AppDimensions.sheetRadius,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppDimensions.space8),
                ),
                if (feed.hasError ||
                    !feed.hasValue ||
                    (entries.isEmpty && openings.isEmpty))
                  SliverToBoxAdapter(
                    child: ChartNotice(
                      feed.hasError
                          ? context.tr('Could not load transactions.')
                          : !feed.hasValue
                          ? context.tr('Loading transactions…')
                          : filter.active
                          ? context.tr('No transactions match these filters.')
                          : context.tr('No transactions yet.'),
                    ),
                  )
                else
                  ChartTransactions(
                    entries: entries,
                    openings: openings,
                    currencies: currencies,
                    walletId: filter.walletId,
                    walletIds: query.walletIds,
                  ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: SizedBox(
                    height:
                        MediaQuery.paddingOf(context).bottom +
                        AppDimensions.space24,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _dateRangeLabel(DateTimeRange dates) {
  final format = DateFormat.yMMMd(appLocaleName);
  return DateUtils.isSameDay(dates.start, dates.end)
      ? format.format(dates.start)
      : '${format.format(dates.start)} – ${format.format(dates.end)}';
}
