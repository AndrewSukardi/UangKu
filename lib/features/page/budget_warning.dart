import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/budgets_dao.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/money_text.dart';

Future<bool> confirmBudgetOverrun(
  BuildContext context,
  WidgetRef ref,
  TransactionFormData form,
) async {
  final dao = ref.read(budgetsDaoProvider);
  final walletId = form.walletId!;
  final currencies = {
    for (final unit in ref.read(currenciesProvider).value ?? const <Currency>[])
      unit.code: unit,
  };
  final now = DateTime.now();
  // Saving an installment plan only posts charges already due.
  final charges = [
    if (!form.installmentActive)
      (date: form.date, amountMinor: form.amount.value)
    else
      for (final line in form.installmentPreview ?? const <InstallmentLine>[])
        if (DateTime.parse(line.chargeDate) case final date
            when !date.isAfter(now))
          (date: date, amountMinor: line.total),
  ];
  if (charges.isEmpty) return true;
  var categoryId = form.categoryId;
  if (form.loanAction case final action?) {
    final entry = LoanEntryKind.forPlan(
      action.kind,
      repayment: action.isRepayment,
    )!;
    categoryId =
        (await ref.read(categoriesDaoProvider).findLoanCategory(entry))?.id;
  }
  final overruns = await dao.expenseOverruns(
    walletId: walletId,
    categoryId: categoryId,
    charges: charges,
  );
  if (!context.mounted) return false;
  if (overruns.isEmpty) return true;
  final incomplete = overruns.any(
    (item) => item.budget.missingRates.isNotEmpty,
  );
  final message = incomplete
      ? context.tr('Some limits need exchange rates. Save this expense anyway?')
      : switch (overruns) {
          [final item] when item.budget.remainingMinor < 0 => context.tr(
            'You’re already over this limit. Save this expense anyway?',
          ),
          [_] => context.tr(
            'This expense would put you over your limit. Save anyway?',
          ),
          _ => context.tr(
            'This expense would exceed {0} limits. Save anyway?',
            [overruns.length],
          ),
        };
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          icon: CircleAvatar(
            backgroundColor: context.extra.warning.container,
            foregroundColor: context.extra.warning.onContainer,
            child: const Icon(PhosphorIconsRegular.warning),
          ),
          title: Text(
            incomplete
                ? context.tr('Check budgets')
                : context.tr('Over budget'),
          ),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppDimensions.space16,
            children: [
              Text(message),
              for (final item in overruns)
                if (item.budget.missingRates.isNotEmpty)
                  Text(
                    context
                        .tr('{0} · Set {1} rates in {2} to check this limit.', [
                          item.budget.name,
                          item.budget.missingRates.join(', '),
                          item.budget.currency,
                        ]),
                  )
                else
                  _BudgetUsage(
                    item: item,
                    currency: currencies[item.budget.currency],
                  ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Save anyway')),
            ),
          ],
        ),
      ) ??
      false;
}

class _BudgetUsage extends StatelessWidget {
  const _BudgetUsage({required this.item, required this.currency});
  final BudgetOverrun item;
  final Currency? currency;

  @override
  Widget build(BuildContext context) {
    final budget = item.budget;
    String money(int amount) => formatMoney(
      amount,
      currency?.minorUnit ?? 0,
      currency?.symbol ?? budget.currency,
    );
    final date = isChinese ? DateFormat.yMMMd() : DateFormat('d MMM y');
    final start = date.format(DateTime.parse(budget.periodStart));
    final end = date.format(DateTime.parse(budget.periodEnd));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppDimensions.space4,
      children: [
        Text(
          '${budget.name} · ${budget.currency}',
          style: context.text.titleMedium,
        ),
        Text(
          '$start – $end',
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        MoneyText(
          context.tr('Used {0} of {1}', [
            money(budget.spentMinor),
            money(budget.budgetMinor),
          ]),
        ),
        MoneyText(context.tr('After saving {0}', [money(item.projectedMinor)])),
        MoneyText(
          context.tr('{0} over limit', [
            money(item.projectedMinor - budget.budgetMinor),
          ]),
          style: context.text.labelLarge?.copyWith(
            color: context.extra.error.foreground,
          ),
        ),
      ],
    );
  }
}
