import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/home_providers.dart';
import 'package:UangKu/features/chart/chart_history.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/features/page/all_debt_page.dart';
import 'package:UangKu/features/page/debt_filters.dart';
import 'package:UangKu/features/page/debt_row.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/features/page/recurring_page.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/history_day_card.dart';
import 'package:UangKu/widgets/history_tile.dart';
import 'package:UangKu/widgets/section_heading.dart';

void _open(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push(AppRoute.slideUp<void>(page));

class RecentActivity extends ConsumerWidget {
  const RecentActivity({
    super.key,
    required this.currencies,
    required this.today,
  });

  final Map<String, Currency> currencies;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(
      transactionsProvider(
        TransactionFilter(
          limit: 3,
          toExclusive: DateTime(today.year, today.month, today.day + 1),
        ),
      ),
    );
    return _ActivitySection(
      heading: SectionHeading(
        title: context.tr('Recent activity'),
        actionLabel: context.tr('View all'),
        onAction: () => _open(context, const TransactionHistoryPage()),
      ),
      message: entries.hasError
          ? context.tr('Could not load recent activity.')
          : !entries.hasValue
          ? context.tr('Loading activity…')
          : context.tr('No transactions yet.'),
      rows: [
        for (final entry in entries.value ?? const <TransactionListItem>[])
          ChartTransactionRow(
            key: ValueKey(entry.tx.id),
            entry: entry,
            walletId: null,
            currencies: currencies,
            dayLabel: historyDayLabel(entry.tx.occurredAtDate, today),
          ),
      ],
    );
  }
}

class UpcomingPayments extends ConsumerStatefulWidget {
  const UpcomingPayments({
    super.key,
    required this.currencies,
    required this.today,
  });

  final Map<String, Currency> currencies;
  final DateTime today;

  @override
  ConsumerState<UpcomingPayments> createState() => _UpcomingPaymentsState();
}

class _UpcomingPaymentsState extends ConsumerState<UpcomingPayments> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(homePaymentsProvider);
    final payments = feed.value ?? const <HomePayment>[];
    final cards = {
      for (final item
          in ref.watch(walletsWithIconProvider(const WalletFilter())).value ??
              const <WalletWithIcon>[])
        if (item.wallet.type == WalletType.creditCard)
          item.wallet.id: item.wallet,
    };
    final categories = {
      for (final item
          in ref.watch(categoriesProvider(CategoryType.expense)).value ??
              const <CategoryWithIcon>[])
        item.category.id: item,
    };
    return _ActivitySection(
      heading: payments.length > 2
          ? SectionHeading(
              title: context.tr('Upcoming payments'),
              actionLabel: _expanded
                  ? context.tr('Show less')
                  : context.tr('See all ({0})', [payments.length]),
              onAction: () => setState(() => _expanded = !_expanded),
            )
          : Row(
              spacing: AppDimensions.space8,
              children: [
                Expanded(
                  child: SectionHeading(title: context.tr('Upcoming payments')),
                ),
                if (payments.isNotEmpty)
                  Text(
                    context.tr('{0} due', [payments.length]),
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
      message: feed.hasError
          ? context.tr('Could not load payments.')
          : !feed.hasValue
          ? context.tr('Loading payments…')
          : context.tr('No payments due in the next 30 days.'),
      rows: [
        for (final payment in payments.take(_expanded ? payments.length : 2))
          _payment(
            context,
            payment,
            categories[payment.rule?.categoryId],
            cards[payment.wallet.walletId],
          ),
      ],
    );
  }

  Widget _payment(
    BuildContext context,
    HomePayment payment,
    CategoryWithIcon? category,
    Wallet? card,
  ) {
    final rule = payment.rule;
    final currency = widget.currencies[payment.wallet.currency];
    final note = rule?.note?.trim() ?? '';
    final title = rule == null
        ? payment.wallet.name
        : note.isNotEmpty
        ? note
        : category?.category.displayName ?? context.tr('Recurring expense');
    final overdue = payment.due.isBefore(widget.today);
    final date = DateFormat.MMMd(appLocaleName).format(payment.due);
    final detail = rule == null
        ? context.tr('Credit card')
        : payment.wallet.name;
    final amount = currency == null
        ? '—'
        : formatMoney(payment.amount, currency.minorUnit, currency.symbol);
    return DebtRow(
      key: ValueKey((payment.wallet.walletId, rule?.id)),
      onTap: () => _open(
        context,
        rule == null ? const AllDebtPage() : const RecurringPage(),
      ),
      leading: rule == null
          ? null
          : IconBadge(
              size: HistoryTile.iconSize,
              background: context.extra.warning.container,
              child: category != null
                  ? CategorySymbol(item: category)
                  : Icon(
                      PhosphorIconsRegular.repeat,
                      color: context.extra.warning.onContainer,
                    ),
            ),
      type: rule == null ? DebtType.cards : null,
      title: title,
      detail:
          '${overdue ? context.tr('Overdue') : context.tr('Due')} $date · $detail',
      overdue: overdue,
      amount: amount,
      onAction: rule == null
          ? cardPaymentAction(context, payment.wallet, card, currency)
          : currency == null
          ? null
          : () => _recordExpense(rule, title, amount, payment.wallet.name),
    );
  }

  Future<void> _recordExpense(
    RecurringRule rule,
    String title,
    String amount,
    String wallet,
  ) async {
    final due = DateFormat.yMMMd(
      appLocaleName,
    ).format(DateTime.parse(rule.nextDueDate));
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('Record payment?')),
        content: Text(
          context.tr(
            'Record {0} from {1} for {2} now? This replaces the automatic entry due {3}.',
            [amount, wallet, title, due],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Record payment')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final feedback = AppSnackBarHost.maybeOf(context);
    try {
      final dao = ref.read(transactionsDaoProvider);
      late bool recorded;
      final saved = await runWalletAction(
        context,
        dao.attachedDatabase,
        {rule.walletId},
        () async {
          recorded = await dao.recordRecurringExpense(rule);
        },
      );
      if (!saved) return;
      feedback?.show(
        recorded
            ? tr('Payment recorded.')
            : tr('This scheduled payment has changed.'),
        error: !recorded,
      );
    } catch (_) {
      feedback?.show(tr('Could not record this payment.'), error: true);
    }
  }
}

class LatestLoans extends ConsumerWidget {
  const LatestLoans({
    super.key,
    required this.receivables,
    required this.currencies,
  });

  final bool receivables;
  final Map<String, Currency> currencies;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(
      receivables ? receivablePlansProvider : debtPlansProvider,
    );
    final outstanding = (feed.value ?? const <PlanSummary>[])
        .where((loan) => !loan.isFinished && loan.remainingMinor > 0)
        .toList();
    String latest(PlanSummary loan) =>
        loan.lastDisbursementAt ??
        loan.firstDisbursementAt ??
        loan.plan.startDate;
    outstanding.sort((a, b) {
      final byDate = latest(b).compareTo(latest(a));
      return byDate != 0 ? byDate : b.plan.id.compareTo(a.plan.id);
    });
    final mixed =
        outstanding.map((loan) => loan.plan.currency).toSet().length > 1;
    String balance(PlanSummary item) {
      final currency = currencies[item.plan.currency];
      if (currency == null) return context.tr('Unavailable');
      return formatMoney(
        item.remainingMinor,
        currency.minorUnit,
        mixed ? currency.code : currency.symbol,
      );
    }

    final label = receivables ? context.tr('receivables') : context.tr('debts');
    return _ActivitySection(
      heading: SectionHeading(
        title: context.tr('Latest {0}', [label]),
        actionLabel: context.tr('View all'),
        onAction: () => _open(
          context,
          AllDebtPage(
            initialFilter: receivables
                ? const DebtFilters(types: {DebtType.receivables})
                : const DebtFilters(),
          ),
        ),
      ),
      message: feed.hasError
          ? context.tr('Could not load {0}.', [label])
          : !feed.hasValue
          ? context.tr('Loading {0}…', [label])
          : context.tr('No outstanding {0}.', [label]),
      rows: [
        for (final item in outstanding.take(2))
          DebtRow.loan(
            context: context,
            item: item,
            currencies: currencies,
            amount: balance(item),
          ),
      ],
    );
  }
}

class _ActivitySection extends StatelessWidget {
  const _ActivitySection({
    required this.heading,
    required this.message,
    required this.rows,
  });

  final Widget heading;
  final String message;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppDimensions.space8,
    children: [
      heading,
      RaisedSurface(
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(AppDimensions.space16),
                child: Text(
                  message,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              )
            : Column(
                children: [
                  for (final (index, row) in rows.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    row,
                  ],
                ],
              ),
      ),
    ],
  );
}
