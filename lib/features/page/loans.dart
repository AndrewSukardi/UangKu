import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/loan_people_provider.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/page/debt_filters.dart';
import 'package:UangKu/features/page/loan_repayment.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/add_icon_button.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/detail_dialog.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/section_heading.dart';
import 'package:UangKu/widgets/swipe_action_row.dart';

enum _LoanSide {
  debt('I owe', 'Total debt'),
  receivable('Owed to me', 'Total owed to you');

  const _LoanSide(this._label, this._totalLabel);

  final String _label;
  String get label => tr(_label);
  final String _totalLabel;
  String get totalLabel => tr(_totalLabel);
}

class LoansPage extends ConsumerStatefulWidget {
  const LoansPage({super.key})
    : _initialSide = _LoanSide.debt,
      initialFilter = const DebtFilters();
  const LoansPage.receivables({
    super.key,
    this.initialFilter = const DebtFilters(),
  }) : _initialSide = _LoanSide.receivable;

  final _LoanSide _initialSide;
  final DebtFilters initialFilter;

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => const PageBackdrop(child: LoansPage()),
        ),
      );

  @override
  ConsumerState<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends ConsumerState<LoansPage> {
  final _feedback = GlobalKey<AppSnackBarHostState>();
  late var _selected = widget._initialSide;
  late var _receivableFilter = widget.initialFilter;
  bool _actionInProgress = false;
  Timer? _settledExpiryTimer;
  DateTime? _nextSettledExpiry;

  Future<void> _filterReceivables() async {
    final result = await showPickerSheet<DebtFilters>(
      context: context,
      compactMaxFraction: .9,
      builder: (_) =>
          DebtFilterSheet(initial: _receivableFilter, receivablesOnly: true),
    );
    if (mounted && result != null) setState(() => _receivableFilter = result);
  }

  @override
  void dispose() {
    _settledExpiryTimer?.cancel();
    super.dispose();
  }

  List<PlanSummary> _visibleLoans(List<PlanSummary> plans) {
    final now = DateTime.now();
    DateTime? nextExpiry;
    final visible = <PlanSummary>[];
    for (final loan in plans) {
      if (loan.isFinished) {
        final expiry = settledLoanExpiry(loan);
        if (expiry == null || !expiry.isAfter(now)) continue;
        if (nextExpiry == null || expiry.isBefore(nextExpiry)) {
          nextExpiry = expiry;
        }
      }
      visible.add(loan);
    }

    if (nextExpiry != _nextSettledExpiry) {
      _settledExpiryTimer?.cancel();
      _nextSettledExpiry = nextExpiry;
      _settledExpiryTimer = nextExpiry == null
          ? null
          : Timer(
              nextExpiry.difference(now),
              () => setState(() => _nextSettledExpiry = null),
            );
    }
    return visible;
  }

  Future<void> _run(
    Future<void> Function() action, {
    String failureMessage = 'Could not update the loan.',
  }) async {
    if (_actionInProgress) return;
    _actionInProgress = true;
    try {
      await action();
    } catch (error) {
      if (mounted) {
        final message = error is StateError || error is ArgumentError
            ? localizedError(error)
            : tr(failureMessage);
        _feedback.currentState?.show(message, error: true);
      }
    } finally {
      _actionInProgress = false;
    }
  }

  Future<void> _repay(
    List<PlanSummary> loans,
    Map<String, Currency> currencies, {
    bool settleAll = false,
  }) async {
    if (loans.any((loan) => !currencies.containsKey(loan.plan.currency))) {
      throw StateError(tr('A loan currency is unavailable.'));
    }
    final recorded = await LoanRepaymentPage.open(
      context,
      loans,
      currencies,
      settleAll: settleAll,
    );
    if (recorded == true && mounted) {
      _feedback.currentState?.show(
        loans.first.plan.kind == PlanKind.debt
            ? tr('Payment recorded.')
            : tr('Collection recorded.'),
      );
    }
  }

  Future<void> _preview(
    PlanSummary loan,
    Map<String, Currency> currencies,
  ) async {
    final selected = await showDialog<PlanSummary>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (_) => _LoanDetailsDialog(
        loan: loan,
        currency: currencies[loan.plan.currency],
      ),
    );
    if (selected != null && mounted) await _repay([selected], currencies);
  }

  Future<void> _edit(PlanSummary loan, Map<String, Currency> currencies) async {
    final openings = await ref
        .read(transactionsDaoProvider)
        .getLoanDisbursements(loan.plan.id);
    if (!mounted) return;
    if (openings.isEmpty) {
      final name = await showDialog<String>(
        context: context,
        animationStyle: AppMotion.sheet(context),
        builder: (_) => _LoanNameDialog(name: _loanName(loan)),
      );
      if (name != null && mounted) {
        await ref.read(plansDaoProvider).renameLoan(loan.plan.id, name);
      }
      return;
    }

    final entry = openings.length == 1
        ? openings.single
        : await showDialog<TransactionDetails<Wallet?>>(
            context: context,
            animationStyle: AppMotion.sheet(context),
            builder: (context) => SimpleDialog(
              title: Row(
                children: [
                  Expanded(
                    child: Text(context.tr('Choose a loan entry to edit')),
                  ),
                  PickerCloseButton(),
                ],
              ),
              contentPadding: AppDimensions.dialogHorizontalPadding.copyWith(
                top: AppDimensions.space16,
                bottom: AppDimensions.space16,
              ),
              children: [
                for (final opening in openings)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: AppDimensions.space8,
                    ),
                    child: PickerChoiceRow(
                      leading: opening.wallet == null
                          ? null
                          : WalletSymbol(type: opening.wallet!.type),
                      title: MoneyText(
                        _money(
                          opening.tx.amountMinor,
                          currencies[loan.plan.currency],
                        ),
                      ),
                      detail: Text(
                        '${opening.wallet?.name ?? context.tr('No wallet')} · ${DateFormat.yMMMd(appLocaleName).format(opening.tx.occurredAtDate)}',
                      ),
                      onTap: () => Navigator.pop(context, opening),
                    ),
                  ),
              ].staggered(),
            ),
          );
    if (!mounted || entry == null) return;
    final currency = currencies[loan.plan.currency];
    if (currency == null) {
      throw StateError(tr('The loan currency is unavailable.'));
    }
    await TransactionPage.edit(context, entry, currency, null, loan: true);
  }

  Future<void> _delete(PlanSummary loan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (context) => AlertDialog(
        title: Text(context.tr('Delete loan?')),
        content: Text(
          context.tr(
            'Delete the loan for {0} and its linked transactions? The affected wallet balances will update.',
            [_loanName(loan)],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            style: AppTheme.destructiveConfirmation(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Delete loan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final dao = ref.read(plansDaoProvider);
    final saved = await runWalletAction(
      context,
      dao.attachedDatabase,
      null,
      () => dao.deleteLoan(loan.plan.id),
      warnEmergency: false,
    );
    if (!saved) return;
    if (mounted) _feedback.currentState?.show(tr('Loan deleted.'));
  }

  Future<void> _saveContact(String person) async {
    final saved = await saveLoanPerson(
      ref.read(appPreferencesProvider.notifier),
      person,
    );
    if (mounted) {
      _feedback.currentState?.show(tr('Saved {0} to loan contacts.', [saved]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedPlans = ref.watch(
      _selected == _LoanSide.debt ? debtPlansProvider : receivablePlansProvider,
    );
    final currencyData = ref.watch(currenciesProvider);
    final currencies = {
      for (final currency in currencyData.value ?? const <Currency>[])
        currency.code: currency,
    };
    final defaultCurrency = ref.watch(settingProvider(defaultCurrencyKey));
    final receivable = _selected == _LoanSide.receivable;
    final filtered = receivable && _receivableFilter.hasWalletOrDate;
    final loanWallets = filtered && _receivableFilter.walletIds.isNotEmpty
        ? ref.watch(loanWalletsProvider)
        : null;
    final plans = selectedPlans.value ?? const <PlanSummary>[];
    final matching = filtered
        ? plans
              .where(
                (item) =>
                    _receivableFilter.matchesLoan(item, loanWallets?.value),
              )
              .toList()
        : plans;
    final visible = _visibleLoans(matching);
    // Bulk collection validates every open plan, including hidden ones.
    final canSettleAll =
        !filtered ||
        matching.where((item) => !item.isFinished).length ==
            plans.where((item) => !item.isFinished).length;
    final colors = context.colors;
    final error =
        selectedPlans.hasError ||
        currencyData.hasError ||
        loanWallets?.hasError == true;
    final loading =
        !selectedPlans.hasValue ||
        !currencyData.hasValue ||
        loanWallets?.hasValue == false;

    List<String> totals() {
      if (error) return [context.tr('Unavailable')];
      if (loading) return [context.tr('Loading…')];

      final byCurrency = <String, int>{};
      for (final item in matching) {
        if (item.isFinished || item.remainingMinor <= 0) continue;
        final code = item.plan.currency;
        byCurrency[code] = (byCurrency[code] ?? 0) + item.remainingMinor;
      }
      if (byCurrency.isEmpty) byCurrency[defaultCurrency ?? 'IDR'] = 0;
      final codes = byCurrency.keys.toList()..sort();
      return [
        for (final code in codes)
          _money(
            byCurrency[code]!,
            currencies[code],
            showCode: codes.length > 1,
          ),
      ];
    }

    return Scaffold(
      backgroundColor: context.glass == null
          ? colors.primaryContainer
          : Colors.transparent,
      appBar: AppBar(
        title: Text(context.tr('Loans')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        backgroundColor: context.glass == null
            ? colors.primaryContainer
            : Colors.transparent,
        foregroundColor: colors.onPrimaryContainer,
        scrolledUnderElevation: 0,
        leading: const BackButton(),
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          if (receivable)
            IconButton(
              tooltip: context.tr('Filter receivables'),
              isSelected: filtered,
              icon: const Icon(PhosphorIconsRegular.funnel),
              selectedIcon: const Icon(PhosphorIconsFill.funnel),
              onPressed: _filterReceivables,
            ),
          AddIconButton(
            tooltip: context.tr('Add loan'),
            onPressed: () => TransactionPage.openLoan(
              context,
              receivable ? LoanAction.lend : LoanAction.borrow,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: AppSnackBarHost(
          key: _feedback,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: AppDimensions.formHorizontalPadding.copyWith(
                    top: AppDimensions.space8,
                    bottom: AppDimensions.space24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDimensions.space16,
                    children: [
                      FormTypeTabs(
                        labels: {
                          for (final side in _LoanSide.values) side: side.label,
                        },
                        selected: _selected,
                        onSelected: (side) => setState(() => _selected = side),
                        appearance: FormTypeTabsAppearance.pill,
                      ),
                      _LoanTotal(
                        label: _selected.totalLabel,
                        amounts: totals(),
                      ),
                    ].staggered(),
                  ),
                ),
              ),
              _LoanHistory(
                side: _selected,
                plans: visible,
                currencies: currencies,
                error: error,
                loading: loading,
                onPreview: (loan) => _run(() => _preview(loan, currencies)),
                onRepayAll: canSettleAll
                    ? (loans) =>
                          _run(() => _repay(loans, currencies, settleAll: true))
                    : null,
                onEdit: (loan) => _run(() => _edit(loan, currencies)),
                onSaveContact: (person) => _run(
                  () => _saveContact(person),
                  failureMessage: context.tr('Could not save the contact.'),
                ),
                onDelete: (loan) => _run(() => _delete(loan)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoanTotal extends StatelessWidget {
  const _LoanTotal({required this.label, required this.amounts});

  final String label;
  final List<String> amounts;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onPrimaryContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppDimensions.space4,
      children: [
        Text(label, style: context.text.bodySmall?.copyWith(color: color)),
        for (final amount in amounts)
          MoneyText(
            amount,
            style: context.text.displaySmall?.copyWith(
              color: color,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
      ],
    );
  }
}

class _LoanHistory extends StatelessWidget {
  const _LoanHistory({
    required this.side,
    required this.plans,
    required this.currencies,
    required this.error,
    required this.loading,
    required this.onPreview,
    required this.onRepayAll,
    required this.onEdit,
    required this.onSaveContact,
    required this.onDelete,
  });

  final _LoanSide side;
  final List<PlanSummary> plans;
  final Map<String, Currency> currencies;
  final bool error;
  final bool loading;
  final ValueChanged<PlanSummary> onPreview;
  final ValueChanged<List<PlanSummary>>? onRepayAll;
  final ValueChanged<PlanSummary> onEdit;
  final ValueChanged<String> onSaveContact;
  final ValueChanged<PlanSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    final outstanding = plans.where((item) => !item.isFinished).toList();
    final settled = plans.where((item) => item.isFinished).toList()
      ..sort((a, b) => _historyDate(b).compareTo(_historyDate(a)));

    Widget group(
      String label,
      List<PlanSummary> entries, {
      bool payable = false,
    }) => SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Reveal(
            child: Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space8,
              ),
              child: SectionHeading(
                title: label,
                actionLabel: payable && onRepayAll != null
                    ? (side == _LoanSide.debt
                          ? context.tr('Pay all')
                          : context.tr('Collect all'))
                    : null,
                onAction: payable && onRepayAll != null
                    ? () => onRepayAll!(entries)
                    : null,
              ),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: revealItems((context, index) {
            final item = entries[index];
            final row = _LoanHistoryRow(
              item: item,
              side: side,
              currency: currencies[item.plan.currency],
            );
            final person = item.plan.counterparty?.trim() ?? '';
            final actions = <SwipeRowAction>[
              if (payable)
                (
                  label: context.tr('Edit loan'),
                  icon: PhosphorIconsRegular.pencilSimple,
                  foreground: context.extra.primaryAction,
                  run: () => onEdit(item),
                ),
              if (person.isNotEmpty)
                (
                  label: context.tr('Save contact'),
                  icon: PhosphorIconsRegular.userPlus,
                  foreground: context.extra.info.onContainer,
                  run: () => onSaveContact(person),
                ),
              if (payable)
                (
                  label: context.tr('Delete loan'),
                  icon: PhosphorIconsRegular.trash,
                  foreground: context.extra.error.onContainer,
                  run: () => onDelete(item),
                ),
            ];
            if (actions.isEmpty) return row;
            return SwipeActionRow(
              key: ValueKey(item.plan.id),
              actions: actions,
              onTap: payable ? () => onPreview(item) : null,
              child: Material(
                color:
                    context.glass?.inset ??
                    context.theme.scaffoldBackgroundColor,
                child: row,
              ),
            );
          }),
        ),
      ],
    );

    return DecoratedSliver(
      decoration: BoxDecoration(
        color: context.glass?.inset ?? context.theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.vertical(
          top: AppDimensions.cardRadius.topLeft,
        ),
      ),
      sliver: SliverMainAxisGroup(
        slivers: [
          const SliverToBoxAdapter(
            child: SizedBox(height: AppDimensions.space8),
          ),
          if (error || loading || plans.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: AppDimensions.formHorizontalPadding.copyWith(
                  top: AppDimensions.space8,
                  bottom: AppDimensions.space16,
                ),
                child: Text(
                  error
                      ? context.tr('Could not load loans.')
                      : loading
                      ? context.tr('Loading loans…')
                      : side == _LoanSide.debt
                      ? context.tr('No outstanding debts.')
                      : context.tr('No outstanding receivables.'),
                  style: context.text.bodyMedium,
                ),
              ),
            )
          else ...[
            if (outstanding.isNotEmpty)
              group(context.tr('Outstanding'), outstanding, payable: true),
            if (settled.isNotEmpty) group(context.tr('Settled'), settled),
          ],
          SliverFillRemaining(
            hasScrollBody: false,
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }
}

class _LoanHistoryRow extends StatelessWidget {
  const _LoanHistoryRow({
    required this.item,
    required this.side,
    required this.currency,
  });

  final PlanSummary item;
  final _LoanSide side;
  final Currency? currency;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final direction = side == _LoanSide.debt
        ? context.extra.error
        : context.extra.success;
    final settled = item.isFinished;
    final date = DateFormat.yMMMd(
      appLocaleName,
    ).format(fromDbLocal(_historyDate(item)));
    final subtitle = settled
        ? item.lastPaymentAt == null
              ? context.tr('Settled')
              : context.tr('Settled {0}', [date])
        : context.tr('Since {0}', [date]);
    return LayoutBuilder(
      builder: (context, constraints) => ListTile(
        contentPadding: AppDimensions.formHorizontalPadding,
        horizontalTitleGap: AppDimensions.space16,
        minVerticalPadding: AppDimensions.space8,
        leading: SizedBox.square(
          dimension: AppDimensions.touchTarget,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: settled ? colors.surfaceContainer : direction.container,
              borderRadius: AppDimensions.controlRadius,
            ),
            child: Icon(
              settled ? PhosphorIconsRegular.check : PhosphorIconsRegular.user,
              color: settled ? colors.onSurfaceVariant : direction.onContainer,
            ),
          ),
        ),
        title: Text(_loanName(item), style: context.text.titleSmall),
        subtitle: Text(subtitle, style: context.text.bodySmall),
        trailing: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.42),
          child: MoneyText(
            _money(settled ? item.totalMinor : item.remainingMinor, currency),
            textAlign: TextAlign.end,
            style: context.text.titleSmall?.copyWith(
              color: settled ? colors.onSurfaceVariant : direction.onContainer,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ),
      ),
    );
  }
}

String _historyDate(PlanSummary item) =>
    (item.isFinished ? item.lastPaymentAt : item.firstDisbursementAt) ??
    item.plan.startDate;

String _loanName(PlanSummary item) {
  final person = item.plan.counterparty?.trim();
  return person == null || person.isEmpty ? item.plan.name : person;
}

String _money(int minor, Currency? currency, {bool showCode = false}) {
  if (currency == null) return '—';
  final prefix = showCode ? currency.code : currency.symbol;
  return '$prefix ${formatMinorAmount(minor, currency.minorUnit)}';
}

class _LoanDetailsDialog extends ConsumerWidget {
  const _LoanDetailsDialog({required this.loan, required this.currency});

  final PlanSummary loan;
  final Currency? currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debt = loan.plan.kind == PlanKind.debt;
    final plans = ref.watch(debt ? debtPlansProvider : receivablePlansProvider);
    final current = plans.value
        ?.where((item) => item.plan.id == loan.plan.id)
        .firstOrNull;
    final accent = debt ? context.extra.error : context.extra.success;
    final note = current?.plan.note?.trim() ?? '';

    return DetailDialog(
      title: context.tr('Loan details'),
      actionLabel: debt ? context.tr('Pay') : context.tr('Collect'),
      onAction:
          current != null &&
              !current.isFinished &&
              current.remainingMinor > 0 &&
              currency != null
          ? () => Navigator.pop(context, current)
          : null,
      content: current == null
          ? Text(context.tr('Loan details are unavailable.'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: AppDimensions.space8,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: AppDimensions.space24,
                    backgroundColor: accent.container,
                    child: Icon(
                      PhosphorIconsRegular.user,
                      color: accent.onContainer,
                    ),
                  ),
                ),
                Text(
                  _loanName(current),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
                Text(
                  context.tr('Outstanding balance'),
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall,
                ),
                MoneyText(
                  _money(current.remainingMinor, currency),
                  textAlign: TextAlign.center,
                  style: context.text.displaySmall?.copyWith(
                    color: accent.onContainer,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
                const Divider(),
                DetailRow(
                  label: context.tr('Type'),
                  value: debt ? context.tr('Debt') : context.tr('Receivable'),
                ),
                DetailRow(
                  label: context.tr('Loan total'),
                  isMoney: true,
                  value: _money(current.totalMinor, currency),
                ),
                DetailRow(
                  label: debt
                      ? context.tr('Paid so far')
                      : context.tr('Collected so far'),
                  isMoney: true,
                  value: _money(current.paidMinor, currency),
                ),
                DetailRow(
                  label: debt
                      ? context.tr('Borrowed on')
                      : context.tr('Lent on'),
                  value: DateFormat.yMMMd(appLocaleName).format(
                    fromDbLocal(
                      current.firstDisbursementAt ?? current.plan.startDate,
                    ),
                  ),
                ),
                if (note.isNotEmpty) ...[
                  const Divider(),
                  Text(context.tr('Note'), style: context.text.labelMedium),
                  Text(note, style: context.text.bodyMedium),
                ],
              ],
            ),
    );
  }
}

class _LoanNameDialog extends StatefulWidget {
  const _LoanNameDialog({required this.name});

  final String name;

  @override
  State<_LoanNameDialog> createState() => _LoanNameDialogState();
}

class _LoanNameDialogState extends State<_LoanNameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('Edit loan')),
    content: AppField.text(
      label: context.tr('Name'),
      hint: context.tr('e.g. Raka'),
      controller: _name,
      maxLength: 80,
      textCapitalization: TextCapitalization.words,
      isRequired: true,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel')),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty || value.text.trim().length > 80
              ? null
              : () => Navigator.pop(context, value.text),
          child: Text(context.tr('Save changes')),
        ),
      ),
    ],
  );
}
