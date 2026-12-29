import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/history_day_card.dart';
import 'package:UangKu/widgets/initial_balance_row.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/section_heading.dart';

import 'wallet_history_row.dart';
import 'wallet_loading.dart';

enum _Flow {
  all('All'),
  incoming('Money in'),
  outgoing('Money out');

  const _Flow(this._label);
  final String _label;
  String get label => tr(_label);
}

class WalletHistory extends ConsumerStatefulWidget {
  const WalletHistory({
    super.key,
    required this.wallet,
    required this.currency,
    required this.currencies,
    required this.history,
    this.title = 'History',
  });

  final Wallet wallet;
  int get walletId => wallet.id;
  final Currency currency;
  final Map<String, Currency> currencies;
  final AsyncValue<List<TransactionListItem>> history;
  final String title;

  @override
  ConsumerState<WalletHistory> createState() => _WalletHistoryState();
}

class _WalletHistoryState extends ConsumerState<WalletHistory> {
  _Flow _flow = _Flow.all;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(localDayProvider);
    final history = widget.history;
    final adjustments = ref.watch(
      walletReconciliationsProvider(widget.walletId),
    );
    final opening = _flow == _Flow.all && adjustments.hasValue
        ? WalletOpening.from(widget.wallet, adjustments.requireValue)
        : null;
    final groups = groupHistoryRows([
      if (_flow == _Flow.all)
        for (final entry in adjustments.value ?? const <WalletReconciliation>[])
          (
            time: DateTime.parse(entry.createdAt).toLocal(),
            build: () => WalletReconciliationRow(
              key: ValueKey(('reconciliation', entry.id)),
              entry: entry,
              currency: widget.currency,
            ),
          ),
      for (final entry in history.value ?? const <TransactionListItem>[])
        if (_flow == _Flow.all ||
            entry.incomingFor(widget.walletId) == (_flow == _Flow.incoming))
          (
            time: entry.tx.occurredAtDate,
            build: () => WalletHistoryRow(
              key: ValueKey(entry.tx.id),
              entry: entry,
              walletId: widget.walletId,
              currency: widget.currency,
              currencies: widget.currencies,
            ),
          ),
      if (opening != null)
        (
          time: opening.time,
          build: () => InitialBalanceRow(
            key: ValueKey(('opening', widget.walletId)),
            opening: opening,
            currency: widget.currency,
          ),
        ),
    ]);
    final days = groups.keys.toList();
    final indexes = {
      for (final (index, day) in days.indexed) ValueKey(day): index + 1,
    };
    return SliverList.builder(
      itemCount: days.isEmpty ? 2 : days.length + 1,
      findChildIndexCallback: (key) => indexes[key],
      itemBuilder: (context, index) {
        if (index == 0) return _heading(context);
        if (days.isEmpty) {
          final all = _flow == _Flow.all;
          final failed = history.hasError || (all && adjustments.hasError);
          if (!failed &&
              (!history.hasValue || (all && !adjustments.hasValue))) {
            return const WalletHistoryLoading();
          }
          return Reveal(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Text(
                failed
                    ? context.tr('Could not load history.')
                    : switch (_flow) {
                        _Flow.all => context.tr('No transactions yet.'),
                        _Flow.incoming => context.tr(
                          'No incoming transactions.',
                        ),
                        _Flow.outgoing => context.tr(
                          'No outgoing transactions.',
                        ),
                      },
                style: context.text.bodyMedium,
              ),
            ),
          );
        }
        final day = days[index - 1];
        final entries = groups[day]!;
        return HistoryDayCard(
          key: ValueKey(day),
          label: historyDayLabel(day, today),
          first: index == 1,
          rows: [for (final row in entries) row.build()],
        );
      },
    );
  }

  Widget _heading(BuildContext context) {
    return Padding(
      padding: AppDimensions.formHorizontalPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Reveal(
            child: SectionHeading(
              title: context.tr(widget.title),
              actionLabel: context.tr('See all'),
              onAction: () => Navigator.of(context, rootNavigator: true).push(
                AppRoute.slideUp<void>(
                  TransactionHistoryPage(initialWalletId: widget.walletId),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: AppDimensions.space8,
            children: [
              for (final flow in _Flow.values)
                FilterPill(
                  label: flow.label,
                  selected: flow == _flow,
                  showCheckmark: false,
                  onPressed: () => setState(() => _flow = flow),
                ),
            ].staggered(),
          ),
        ],
      ),
    );
  }
}
