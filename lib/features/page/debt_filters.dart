import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/wallet/credit_card_activity.dart';
import 'package:UangKu/widgets/multi_select_filter_sheet.dart';

enum DebtType {
  cards('Credit cards', PhosphorIconsRegular.creditCard),
  loans('Personal IOUs', PhosphorIconsRegular.user),
  receivables('Owed to you', PhosphorIconsRegular.arrowDown);

  const DebtType(this._label, this.icon);
  final String _label;
  String get label => tr(_label);
  final IconData icon;
}

DateTime? cardFilterDate(WalletBalance card, DateTime today) {
  if (card.paymentDueMinor == 0) return card.unbilledStatementDate;
  return card.dueDay == null
      ? null
      : cardPaymentDate(card, card.dueDay!, today);
}

DateTime loanStartDate(PlanSummary loan) =>
    fromDbLocal(loan.firstDisbursementAt ?? loan.plan.startDate);

DateTime? settledLoanExpiry(PlanSummary loan) =>
    DateTime.tryParse(loan.lastPaymentAt ?? '')?.add(const Duration(days: 1));

DateTime _month(DateTime date) => DateTime(date.year, date.month);

class DebtFilters {
  const DebtFilters({
    this.types = const {},
    this.walletIds = const {},
    this.months = const {},
    this.range,
  });

  final Set<DebtType> types;
  final Set<int> walletIds;
  final Set<DateTime> months;
  final DateTimeRange? range;

  DebtType? get singleType => types.length == 1 ? types.single : null;
  bool get hasWalletOrDate =>
      walletIds.isNotEmpty || months.isNotEmpty || range != null;
  bool get active =>
      hasWalletOrDate ||
      (types.isNotEmpty && types.length < DebtType.values.length);

  bool includes(DebtType type) => types.isEmpty || types.contains(type);

  bool matchesCard(WalletBalance card, DateTime today) =>
      includes(DebtType.cards) &&
      card.usedCreditMinor > 0 &&
      (walletIds.isEmpty || walletIds.contains(card.walletId)) &&
      matchesDate(cardFilterDate(card, today));

  bool matchesOutstandingLoan(
    PlanSummary loan,
    Map<int, Set<int>>? walletsByPlan,
  ) =>
      !loan.isFinished &&
      loan.remainingMinor > 0 &&
      matchesLoan(loan, walletsByPlan);

  bool matchesLoan(PlanSummary loan, Map<int, Set<int>>? walletsByPlan) {
    if (!matchesDate(loanStartDate(loan))) return false;
    if (walletIds.isEmpty) return true;
    final ids = walletsByPlan?[loan.plan.id];
    return ids?.any(walletIds.contains) ??
        walletIds.contains(loan.plan.walletId);
  }

  bool matchesDate(DateTime? date) {
    if (months.isEmpty && range == null) return true;
    if (date == null) return false;
    if (range case final dates?) {
      final day = DateUtils.dateOnly(date);
      return !day.isBefore(dates.start) && !day.isAfter(dates.end);
    }
    return months.contains(_month(date));
  }
}

class DebtFilterSheet extends ConsumerWidget {
  const DebtFilterSheet({
    super.key,
    required this.initial,
    this.receivablesOnly = false,
  });
  final DebtFilters initial;
  final bool receivablesOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(localDayProvider);
    final balances = receivablesOnly ? null : ref.watch(walletBalancesProvider);
    final debts = receivablesOnly ? null : ref.watch(debtPlansProvider);
    final owed = ref.watch(receivablePlansProvider);
    final cards = balances?.value ?? const <WalletBalance>[];
    final loans = [...?debts?.value, ...?owed.value];
    return MultiSelectFilterSheet<DebtType, DebtFilters>(
      title: receivablesOnly
          ? context.tr('Filter receivables')
          : context.tr('Filter debt'),
      typeLabel: context.tr('Debt type'),
      typeOptions: {
        if (!receivablesOnly)
          for (final type in DebtType.values) type: type.label,
      },
      monthHint: receivablesOnly
          ? context.tr('When you first lent the money.')
          : context.tr(
              'Card due or closing date, or when you first borrowed or lent the money.',
            ),
      monthOptions: [
        for (final card in cards)
          if (card.usedCreditMinor > 0) ?cardFilterDate(card, today),
        for (final loan in loans)
          if (!loan.isFinished && loan.remainingMinor > 0) loanStartDate(loan),
      ],
      initialTypes: receivablesOnly ? const {} : initial.types,
      initialWallets: initial.walletIds,
      initialMonths: initial.months,
      initialRange: initial.range,
      createFilter: (types, wallets, _, months, range) => DebtFilters(
        types: types,
        walletIds: wallets,
        months: months,
        range: range,
      ),
      resultLabel: (ref, filter) {
        final linked =
            filter.walletIds.isNotEmpty && filter.singleType != DebtType.cards
            ? ref.watch(loanWalletsProvider)
            : null;
        if ([
          ?balances,
          ?debts,
          owed,
          ?linked,
        ].any((source) => !source.hasValue)) {
          return null;
        }
        final wallets = linked?.value;
        if (receivablesOnly) {
          final now = DateTime.now();
          final count = owed.requireValue
              .where(
                (item) =>
                    filter.matchesLoan(item, wallets) &&
                    (!item.isFinished ||
                        (settledLoanExpiry(item)?.isAfter(now) ?? false)),
              )
              .length;
          return count == 1
              ? context.tr('Show 1 receivable')
              : context.tr('Show {0} receivables', [count]);
        }
        bool matches(PlanSummary item) =>
            filter.matchesOutstandingLoan(item, wallets);
        var count = cards
            .where((card) => filter.matchesCard(card, today))
            .length;
        if (filter.includes(DebtType.loans)) {
          count += debts!.requireValue.where(matches).length;
        }
        if (filter.includes(DebtType.receivables)) {
          count += owed.requireValue.where(matches).length;
        }
        return count == 1
            ? context.tr('Show 1 result')
            : context.tr('Show {0} results', [count]);
      },
    );
  }
}
