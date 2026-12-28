import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/card_billing.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/page/plan_details_dialog.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/detail_dialog.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/section_heading.dart';

extension CardStatementDisplay on WalletBalance {
  // A negative ledger balance without a payable bill belongs to the open
  // cycle. Reserved principal for future installments is outside this balance.
  DateTime? get unbilledStatementDate {
    final closed = statementDate;
    final day = statementDay;
    if (paymentDueMinor > 0 ||
        balanceMinor >= 0 ||
        closed == null ||
        day == null) {
      return null;
    }
    return cardDay(closed.year, closed.month + 1, day);
  }
}

DateTime cardPaymentDate(WalletBalance? balance, int dueDay, DateTime today) {
  if (balance?.unbilledStatementDate case final close?) {
    return dueForStatement(close, dueDay);
  }
  if (balance?.dueDate case final date?) return date;
  // Older cards may have a due day without a statement cycle.
  final due = cardDay(today.year, today.month, dueDay);
  return today.day <= due.day
      ? due
      : cardDay(today.year, today.month + 1, dueDay);
}

int? cardMinimumDue(List<CardStatement>? statements, DateTime? due) {
  if (due == null) return null;
  return statements
      ?.where(
        (s) =>
            !s.isPaid && DateUtils.isSameDay(DateTime.tryParse(s.dueDate), due),
      )
      .firstOrNull
      ?.minDueMinor;
}

enum _CardTab { history, debt }

class CreditCardActivity extends StatefulWidget {
  const CreditCardActivity({
    super.key,
    required this.wallet,
    required this.balance,
    required this.currency,
    required this.history,
  });

  final Wallet wallet;
  final WalletBalance balance;
  final Currency currency;
  final Widget history;

  @override
  State<CreditCardActivity> createState() => _CreditCardActivityState();
}

class _CreditCardActivityState extends State<CreditCardActivity> {
  _CardTab _tab = _CardTab.history;

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: AppDimensions.formHorizontalPadding.copyWith(
            bottom: AppDimensions.space16,
          ),
          child: Reveal(
            child: FormTypeTabs<_CardTab>(
              labels: {
                _CardTab.history: context.tr('History'),
                _CardTab.debt: context.tr('Debt'),
              },
              icons: const {
                _CardTab.history: PhosphorIconsRegular.receipt,
                _CardTab.debt: PhosphorIconsRegular.creditCard,
              },
              selected: _tab,
              onSelected: (tab) => setState(() => _tab = tab),
            ),
          ),
        ),
      ),
      SliverVisibility(
        visible: _tab == _CardTab.history,
        maintainState: true,
        sliver: widget.history,
      ),
      if (_tab == _CardTab.debt)
        SliverToBoxAdapter(
          child: Padding(
            padding: AppDimensions.formHorizontalPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDimensions.space16,
              children: [
                _Statement(
                  wallet: widget.wallet,
                  balance: widget.balance,
                  currency: widget.currency,
                ),
                _Installments(wallet: widget.wallet, currency: widget.currency),
              ].staggered(),
            ),
          ),
        ),
    ],
  );
}

String _money(int amount, Currency currency) =>
    formatMoney(amount, currency.minorUnit, currency.symbol);

class _Statement extends ConsumerWidget {
  const _Statement({
    required this.wallet,
    required this.balance,
    required this.currency,
  });

  final Wallet wallet;
  final WalletBalance balance;
  final Currency currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(localDayProvider);
    final payable = balance.paymentDueMinor;
    final close = balance.unbilledStatementDate;
    final amount = close == null ? payable : -balance.balanceMinor;
    final due = wallet.dueDay == null
        ? null
        : cardPaymentDate(balance, wallet.dueDay!, today);
    final overdue = due != null && due.isBefore(today);
    final accent = overdue ? context.extra.error : context.extra.warning;
    final statements = ref.watch(cardStatementsProvider(wallet.id));
    final minimum = cardMinimumDue(statements.value, due);
    final label = context.text.labelSmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final amountStyle = context.text.headlineMedium?.copyWith(
      fontFeatures: AppTypography.tabularFigures,
    );
    return RaisedSurface(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppDimensions.space16,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDimensions.space4,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppDimensions.space8,
                  runSpacing: AppDimensions.space4,
                  children: [
                    Text(
                      close == null
                          ? context.tr('Incoming statement')
                          : context.tr('Unbilled balance'),
                      style: label,
                    ),
                    if (amount > 0 && due != null)
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: accent.container,
                          shape: const StadiumBorder(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.space8,
                            vertical: AppDimensions.space4,
                          ),
                          child: Text(
                            '${overdue ? context.tr('Overdue') : context.tr('Due')} ${DateFormat.MMMd(appLocaleName).format(due)}',
                            style: context.text.labelSmall?.copyWith(
                              color: accent.onContainer,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                FittedBox(
                  alignment: AlignmentDirectional.centerStart,
                  fit: BoxFit.scaleDown,
                  child: MoneyText(
                    _money(amount, currency),
                    style: amountStyle,
                  ),
                ),
              ],
            ),
            const Divider(height: 1),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space8,
              children: [
                if (close != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('Statement closes'), style: label),
                      Text(
                        DateFormat.yMMMd(appLocaleName).format(close),
                        style: context.text.titleSmall,
                      ),
                    ],
                  )
                else if (payable == 0)
                  Text(
                    context.tr('No payment due'),
                    style: context.text.bodyMedium,
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('Min. payment'), style: label),
                      if (minimum != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: MoneyText(
                            _money(minimum, currency),
                            style: context.text.titleSmall,
                          ),
                        )
                      else
                        Text(
                          statements.hasError
                              ? context.tr('Unavailable')
                              : statements.isLoading
                              ? context.tr('Loading…')
                              : context.tr('Not provided'),
                          style: context.text.bodyMedium,
                        ),
                    ],
                  ),
                FilledButton(
                  style: AppTheme.compactConfirmation(context).copyWith(
                    padding: const WidgetStatePropertyAll(
                      AppDimensions.formHorizontalPadding,
                    ),
                  ),
                  onPressed: payable == 0
                      ? null
                      : () => TransactionPage.openCardPayment(
                          context,
                          card: wallet,
                          currency: currency,
                          paymentDueMinor: payable,
                        ),
                  child: Text(context.tr('Pay bill')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Installments extends ConsumerWidget {
  const _Installments({required this.wallet, required this.currency});

  final Wallet wallet;
  final Currency currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(activeCardInstallmentsProvider(wallet.id));
    final plans = feed.value;
    final categories = {
      if (plans != null && plans.isNotEmpty)
        for (final item
            in ref.watch(categoriesProvider(CategoryType.expense)).value ??
                const <CategoryWithIcon>[])
          item.category.id: item,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        Row(
          children: [
            Expanded(child: SectionHeading(title: context.tr('Installments'))),
            if (plans != null)
              Text(
                context.tr('{0} active', [plans.length]),
                style: context.text.labelSmall,
              ),
          ],
        ),
        RaisedSurface(
          child: plans == null || plans.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppDimensions.space16),
                  child: Text(
                    feed.hasError
                        ? context.tr('Could not load installments.')
                        : feed.isLoading
                        ? context.tr('Loading installments…')
                        : context.tr('No active installments.'),
                    style: context.text.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    for (final (index, item) in plans.indexed) ...[
                      if (index > 0) const Divider(height: 1),
                      InkWell(
                        onTap: () => PlanDetailsDialog(
                          plan: item.plan,
                          remaining: _money(item.remainingMinor, currency),
                          installmentDetails: _InstallmentDetails(
                            item: item,
                            wallet: wallet,
                            currency: currency,
                            category: categories[item.plan.categoryId],
                          ),
                        ).show(context),
                        child: _InstallmentRow(
                          item: item,
                          currency: currency,
                          category: categories[item.plan.categoryId],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _InstallmentDetails extends StatelessWidget {
  const _InstallmentDetails({
    required this.item,
    required this.wallet,
    required this.currency,
    required this.category,
  });

  final CardInstallmentProgress item;
  final Wallet wallet;
  final Currency currency;
  final CategoryWithIcon? category;

  @override
  Widget build(BuildContext context) {
    final plan = item.plan;
    final accent = context.extra.aqua;
    return SingleChildScrollView(
      padding: AppDimensions.dialogHorizontalPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space8,
        children: [
          Center(
            child: IconBadge(
              size: AppDimensions.touchTarget,
              background: accent.container,
              child: category == null
                  ? Icon(
                      PhosphorIconsRegular.creditCard,
                      color: accent.onContainer,
                    )
                  : CategorySymbol(item: category),
            ),
          ),
          Text(
            plan.name,
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: MoneyText(
              _money(plan.principalMinor, currency),
              style: context.text.displaySmall?.copyWith(
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
          const Divider(),
          DetailRow(
            label: context.tr('Type'),
            value: context.tr('Card installment'),
          ),
          DetailRow(label: context.tr('Wallet'), value: wallet.name),
          if (category case final category?)
            DetailRow(
              label: context.tr('Category'),
              value: category.category.displayName,
            ),
          DetailRow(
            label: context.tr('Purchase date'),
            value: DateFormat.yMMMd().format(fromDbLocal(plan.startDate)),
          ),
          DetailRow(
            label: context.tr('Posted'),
            value: context.tr('{0} of {1}', [item.posted, item.scheduled]),
          ),
          DetailRow(
            label: context.tr('Next charge'),
            value: _money(item.nextMinor, currency),
            isMoney: true,
          ),
          DetailRow(
            label: context.tr('Remaining'),
            value: _money(item.remainingMinor, currency),
            isMoney: true,
          ),
        ],
      ),
    );
  }
}

class _InstallmentRow extends StatelessWidget {
  const _InstallmentRow({
    required this.item,
    required this.currency,
    required this.category,
  });

  final CardInstallmentProgress item;
  final Currency currency;
  final CategoryWithIcon? category;

  @override
  Widget build(BuildContext context) {
    final progress = context.tr('{0} of {1} posted', [
      item.posted,
      item.scheduled,
    ]);
    final detail = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final accent = category == null
        ? context.extra.lavender
        : context.extra.aqua;
    return Padding(
      padding: const EdgeInsets.all(AppDimensions.space16),
      child: Column(
        spacing: AppDimensions.space8,
        children: [
          Row(
            spacing: AppDimensions.space8,
            children: [
              IconBadge(
                size: AppDimensions.space32 + AppDimensions.space8,
                background: accent.container,
                child: category == null
                    ? Icon(
                        PhosphorIconsRegular.creditCard,
                        color: accent.foreground,
                        size: AppDimensions.iconSize,
                      )
                    : CategorySymbol(item: category),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppDimensions.space4,
                  children: [
                    LayoutBuilder(
                      builder: (context, bounds) {
                        final title = Text(
                          item.plan.name,
                          style: context.text.titleSmall,
                        );
                        final amount = FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: MoneyText(
                            _money(item.remainingMinor, currency),
                            style: context.text.titleSmall?.copyWith(
                              fontFeatures: AppTypography.tabularFigures,
                            ),
                          ),
                        );
                        if (MediaQuery.textScalerOf(context).scale(16) > 20) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [title, amount],
                          );
                        }
                        return Row(
                          spacing: AppDimensions.space8,
                          children: [
                            Expanded(child: title),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: bounds.maxWidth * 0.46,
                              ),
                              child: amount,
                            ),
                          ],
                        );
                      },
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: context.tr('{0} · Next ', [progress])),
                          moneySpan(context, _money(item.nextMinor, currency)),
                        ],
                      ),
                      style: detail,
                    ),
                  ],
                ),
              ),
            ],
          ),
          LinearProgressIndicator(
            value: item.posted / item.scheduled,
            semanticsLabel: item.plan.name,
            color: context.colors.primary,
            backgroundColor: context.colors.surfaceContainerHighest,
            borderRadius: AppDimensions.controlRadius,
          ),
        ],
      ),
    );
  }
}
