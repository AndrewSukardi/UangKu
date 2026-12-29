import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/features/page/debt_filters.dart';
import 'package:UangKu/features/page/debt_row.dart';
import 'package:UangKu/features/wallet/credit_card_activity.dart';
import 'package:UangKu/features/wallet/transaction_preview_dialog.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/detail_dialog.dart';
import 'package:UangKu/widgets/filtered_list_scaffold.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/section_heading.dart';

class AllDebtPage extends StatefulWidget {
  const AllDebtPage({super.key, this.initialFilter = const DebtFilters()});

  final DebtFilters initialFilter;

  @override
  State<AllDebtPage> createState() => _AllDebtPageState();
}

class _AllDebtPageState extends State<AllDebtPage> {
  late var _filter = widget.initialFilter;

  Future<void> _chooseFilter() async {
    final result = await showPickerSheet<DebtFilters>(
      context: context,
      compactMaxFraction: .9,
      builder: (_) => DebtFilterSheet(initial: _filter),
    );
    if (mounted && result != null) setState(() => _filter = result);
  }

  @override
  Widget build(BuildContext context) => FilteredListScaffold(
    title: context.tr('All Debt'),
    filterTooltip: context.tr('Filter debt'),
    filtered: _filter.active,
    onFilter: _chooseFilter,
    child: AppSnackBarHost(child: _DebtList(filter: _filter)),
  );
}

Map<String, int> _totals(Iterable<(String, int)> entries) {
  final totals = <String, int>{};
  for (final (code, amount) in entries) {
    totals[code] = (totals[code] ?? 0) + amount;
  }
  return totals;
}

class _DebtList extends ConsumerWidget {
  const _DebtList({required this.filter});

  final DebtFilters filter;

  void _showCardTransactions(
    BuildContext context, {
    required int walletId,
    required String title,
    required String detail,
    required String amount,
  }) {
    showDialog<void>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          final feed = ref.watch(
            transactionsProvider(TransactionFilter(walletId: walletId)),
          );
          final currencies = {
            for (final unit
                in ref.watch(currenciesProvider).value ?? const <Currency>[])
              unit.code: unit,
          };
          final entries = feed.value;
          if (feed.hasError || entries == null || entries.isEmpty) {
            return DetailDialog(
              title: title,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppDimensions.space8,
                children: [
                  DetailRow(
                    label: context.tr('Outstanding balance'),
                    value: amount,
                    isMoney: true,
                  ),
                  Text(detail),
                  Text(
                    feed.hasError
                        ? context.tr('Could not load transactions.')
                        : entries == null
                        ? context.tr('Loading transactions…')
                        : context.tr('No recorded transactions.'),
                  ),
                ],
              ),
            );
          }
          if (entries.length == 1) {
            return TransactionPreviewDialog(
              entry: entries.single,
              title: entries.single.historyTitle,
              walletId: walletId,
              currencies: currencies,
            );
          }
          return _DebtHistory(
            title: title,
            entries: entries,
            walletId: walletId,
            currencies: currencies,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balances = ref.watch(walletBalancesProvider);
    final wallets = ref.watch(walletsWithIconProvider(const WalletFilter()));
    final debts = ref.watch(debtPlansProvider);
    final receivables = ref.watch(receivablePlansProvider);
    final units = ref.watch(currenciesProvider);
    final loanWallets =
        filter.walletIds.isNotEmpty && filter.singleType != DebtType.cards
        ? ref.watch(loanWalletsProvider)
        : null;
    final sources = [
      balances,
      wallets,
      debts,
      receivables,
      units,
      ?loanWallets,
    ];
    if (sources.any((source) => source.hasError)) {
      return Center(child: Text(context.tr('Could not load debt.')));
    }
    if (sources.any((source) => !source.hasValue)) {
      return const Center(child: CircularProgressIndicator());
    }

    final currencies = {for (final c in units.requireValue) c.code: c};
    final preferred = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
    final byId = {for (final w in wallets.requireValue) w.wallet.id: w.wallet};
    // Used credit includes reserved installment principal. Only the statement
    // balance can be paid, even when the card has additional unbilled charges.
    final today = ref.watch(localDayProvider);
    final cards = balances.requireValue.where(
      (card) => filter.matchesCard(card, today),
    );
    bool matches(PlanSummary item) =>
        filter.matchesOutstandingLoan(item, loanWallets?.requireValue);
    final loans = filter.includes(DebtType.loans)
        ? debts.requireValue.where(matches).toList()
        : const <PlanSummary>[];
    final owed = filter.includes(DebtType.receivables)
        ? receivables.requireValue.where(matches).toList()
        : const <PlanSummary>[];
    final cardTotals = _totals(
      cards.map((b) => (b.currency, b.usedCreditMinor)),
    );
    final loanTotals = _totals(
      loans.map((l) => (l.plan.currency, l.remainingMinor)),
    );
    final owedTotals = _totals(
      owed.map((l) => (l.plan.currency, l.remainingMinor)),
    );
    final total = _totals([
      for (final e in cardTotals.entries) (e.key, e.value),
      for (final e in loanTotals.entries) (e.key, e.value),
    ]);
    final empty = total.isEmpty && owedTotals.isEmpty;
    final showOwedTotal =
        filter.singleType == DebtType.receivables ||
        (filter.active && total.isEmpty && owedTotals.isNotEmpty);
    final summary = showOwedTotal ? owedTotals : total;
    final mixed = {...summary.keys, ...owedTotals.keys}.length > 1;
    String money(String code, int amount) {
      final unit = currencies[code];
      if (unit == null) return context.tr('Unavailable');
      return formatMoney(amount, unit.minorUnit, mixed ? code : unit.symbol);
    }

    List<String> amounts(Map<String, int> values) => [
      for (final code in values.keys.toList()..sort())
        money(code, values[code]!),
    ];

    final date = DateFormat.MMMd(appLocaleName);
    Widget cardRow(WalletBalance card) {
      final wallet = byId[card.walletId];
      final currency = currencies[card.currency];
      final due = cardFilterDate(card, today);
      final payable = card.paymentDueMinor;
      final close = card.unbilledStatementDate;
      final minimum =
          payable > 0 && due != null && payable == card.usedCreditMinor
          ? cardMinimumDue(
              ref.watch(cardStatementsProvider(card.walletId)).value,
              due,
            )
          : null;
      final detail = [
        if (payable > 0) ...[
          if (due != null)
            '${due.isBefore(today) ? context.tr('Overdue') : context.tr('Due')} ${date.format(due)}'
          else
            context.tr('Payment due'),
          if (payable != card.usedCreditMinor)
            context.tr('Bill {0}', [money(card.currency, payable)])
          else if (minimum != null)
            context.tr('Min. {0}', [money(card.currency, minimum)]),
        ] else if (close != null)
          context.tr('Unbilled · Closes {0}', [date.format(close)])
        else
          context.tr('No payment due'),
      ].join(' · ');
      final amount = money(card.currency, card.usedCreditMinor);
      return DebtRow(
        key: ValueKey(('card', card.walletId)),
        onTap: () => _showCardTransactions(
          context,
          walletId: card.walletId,
          title: card.name,
          detail: detail,
          amount: amount,
        ),
        title: card.name,
        detail: detail,
        amount: amount,
        type: DebtType.cards,
        onAction: cardPaymentAction(context, card, wallet, currency),
      );
    }

    Widget loanRow(PlanSummary item) => DebtRow.loan(
      context: context,
      item: item,
      currencies: currencies,
      amount: money(item.plan.currency, item.remainingMinor),
    );

    return CustomScrollView(
      key: ValueKey(filter),
      slivers: [
        SliverToBoxAdapter(
          child: Reveal(
            child: _Summary(
              filter: filter,
              total: amounts(summary.isEmpty ? {preferred: 0} : summary),
              showOwedTotal: showOwedTotal,
              cards: amounts(cardTotals),
              loans: amounts(loanTotals),
            ),
          ),
        ),
        DecoratedSliver(
          decoration: BoxDecoration(
            color:
                context.glass?.inset ?? context.theme.scaffoldBackgroundColor,
            borderRadius: AppDimensions.sheetRadius,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppDimensions.space16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDimensions.space16,
                    children: [
                      if (empty)
                        Reveal(
                          child: Text(switch (filter.singleType) {
                            DebtType.receivables =>
                              filter.hasWalletOrDate
                                  ? context.tr(
                                      'No receivables match these filters.',
                                    )
                                  : context.tr('No outstanding receivables.'),
                            _ when filter.hasWalletOrDate => context.tr(
                              'No debts match these filters.',
                            ),
                            null => context.tr('No outstanding debts.'),
                            DebtType.cards => context.tr(
                              'No outstanding credit card debt.',
                            ),
                            DebtType.loans => context.tr(
                              'No outstanding personal IOUs.',
                            ),
                          }),
                        ),
                      if (cards.isNotEmpty)
                        _Group(
                          key: const ValueKey(DebtType.cards),
                          title: DebtType.cards.label,
                          totals: amounts(cardTotals),
                          rows: cards.map(cardRow).toList(),
                        ),
                      if (loans.isNotEmpty)
                        _Group(
                          key: const ValueKey(DebtType.loans),
                          title: DebtType.loans.label,
                          totals: amounts(loanTotals),
                          rows: loans.map(loanRow).toList(),
                        ),
                      if (owed.isNotEmpty)
                        _Group(
                          key: const ValueKey(DebtType.receivables),
                          title: DebtType.receivables.label,
                          totals: amounts(owedTotals),
                          rows: owed.map(loanRow).toList(),
                        ),
                    ],
                  ),
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.filter,
    required this.showOwedTotal,
    required this.total,
    required this.cards,
    required this.loans,
  });

  final DebtFilters filter;
  final bool showOwedTotal;
  final List<String> total, cards, loans;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onPrimaryContainer;
    Widget badge(String label, String amount) => DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: context.controlColor,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.space16,
          vertical: AppDimensions.space4,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText('$label $amount', style: context.text.labelSmall),
        ),
      ),
    );
    return Padding(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space8,
        bottom: AppDimensions.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppDimensions.space4,
        children: [
          Text(switch (showOwedTotal
              ? DebtType.receivables
              : filter.singleType) {
            null =>
              filter.active
                  ? context.tr('Filtered debt')
                  : context.tr('Total you owe'),
            DebtType.cards => context.tr('Credit card debt'),
            DebtType.loans => context.tr('Personal IOU total'),
            DebtType.receivables => context.tr('Total owed to you'),
          }, style: context.text.bodyMedium?.copyWith(color: color)),
          DebtAmounts(
            total,
            style: context.text.displaySmall?.copyWith(color: color),
            start: true,
          ),
          if (cards.isNotEmpty && loans.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppDimensions.space4),
              child: Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  for (final amount in cards)
                    badge(context.tr('Cards'), amount),
                  for (final amount in loans) badge(context.tr('IOUs'), amount),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    super.key,
    required this.title,
    required this.totals,
    required this.rows,
  });

  final String title;
  final List<String> totals;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Reveal(
    child: Column(
      spacing: AppDimensions.space8,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: AppDimensions.space8,
          children: [
            Flexible(child: SectionHeading(title: title)),
            Flexible(
              child: DebtAmounts(totals, style: context.text.labelMedium),
            ),
          ],
        ),
        RaisedSurface(
          child: Column(
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const Divider(height: 1),
                row,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _DebtHistory extends StatelessWidget {
  const _DebtHistory({
    required this.title,
    required this.entries,
    required this.walletId,
    required this.currencies,
  });

  final String title;
  final List<TransactionListItem> entries;
  final int? walletId;
  final Map<String, Currency> currencies;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(AppDimensions.space16),
    backgroundColor:
        context.glass?.overlay ?? context.theme.scaffoldBackgroundColor,
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppDimensions.space16,
            AppDimensions.space8,
            AppDimensions.space8,
            0,
          ),
          child: Row(
            children: [
              Expanded(child: Text(title, style: context.text.titleMedium)),
              const CloseButton(),
            ],
          ),
        ),
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            slivers: [
              ChartTransactions(
                entries: entries,
                currencies: currencies,
                walletId: walletId,
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: AppDimensions.space16),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
