import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:UangKu/core/database/installment_calculator.dart';
import 'package:UangKu/widgets/option_picker_field.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/optional_action.dart';

String _formatCurrency(int amount, String symbol, int minorUnit) =>
    '$symbol ${formatMinorAmount(amount, minorUnit)}';

class InstallmentSection extends StatelessWidget {
  final TransactionFormData form;
  const InstallmentSection({super.key, required this.form});

  @override
  Widget build(BuildContext context) {
    final currency = form.sourceCurrency;
    final symbol = currency?.symbol ?? form.walletCurrency ?? '';
    final minorUnit = currency?.minorUnit ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormFieldHeader(
          label: context.tr('Installments'),
          onClose: () => form.setUseInstallment(false),
        ),
        if (form.useInstallment) ...[
          AppField.number(
            label: context.tr('Installment term'),
            isRequired: true,
            hint: context.tr('e.g. 12'),
            helper: context.tr('Number of months (1 to 60)'),
            controller: form.termCtrl,
            maxLength: 2,
            validator: (v) {
              final n = int.tryParse(v ?? '');
              return (n == null || n < 1 || n > 60)
                  ? context.tr('Enter 1 to 60 months')
                  : null;
            },
          ),
          if (form.statementDay != null) ...[
            const SizedBox(height: AppDimensions.space16),
            OptionPickerField(
              label: context.tr('First installment'),
              isRequired: true,
              searchHint: context.tr('Search installment options'),
              optionLeading: (_) =>
                  const Icon(PhosphorIconsRegular.calendarBlank),
              options: {
                CardInstallmentTiming.statement: context.tr(
                  'Upcoming statement',
                ),
                CardInstallmentTiming.conversion: context.tr('Conversion date'),
                CardInstallmentTiming.followingStatement: context.tr(
                  'Following statement',
                ),
              },
              optionDescriptions: {
                CardInstallmentTiming.statement: context.tr(
                  'Start on the first statement on or after this transaction.',
                ),
                CardInstallmentTiming.conversion: context.tr(
                  'Charge on the entered date, then the day after each statement.',
                ),
                CardInstallmentTiming.followingStatement: context.tr(
                  'Skip the upcoming statement and start one cycle later.',
                ),
              },
              value: form.timing,
              onSelected: form.setTiming,
            ),
            if (form.installmentPreview case final lines?)
              Text(
                context.tr('First charge on {0}', [
                  DateFormat.yMMMd().format(
                    DateTime.parse(lines.first.chargeDate),
                  ),
                ]),
                style: context.text.bodySmall,
              ),
          ],
          for (final (index, interest) in form.interests.indexed) ...[
            const SizedBox(height: AppDimensions.space16),
            _InterestCard(
              key: GlobalObjectKey(interest),
              index: index,
              item: interest,
              term: form.termMonths,
              onRemove: () => form.removeInterest(interest),
            ),
          ],
          for (final (index, fee) in form.fees.indexed) ...[
            const SizedBox(height: AppDimensions.space16),
            _FeeCard(
              key: GlobalObjectKey(fee),
              index: index,
              fee: fee,
              term: form.termMonths,
              symbol: symbol,
              minorUnit: minorUnit,
              onRemove: () => form.removeFee(fee),
            ),
          ],
          const SizedBox(height: AppDimensions.space16),
          _Preview(form: form, symbol: symbol, minorUnit: minorUnit),
        ],
      ],
    );
  }
}

class _InterestCard extends StatelessWidget {
  final int index, term;
  final InterestForm item;
  final VoidCallback onRemove;

  const _InterestCard({
    super.key,
    required this.index,
    required this.item,
    required this.term,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FormFieldHeader(
        label: context.tr('Interest {0}', [index + 1]),
        onClose: onRemove,
      ),
      _MonthRangeFields(from: item.fromCtrl, to: item.toCtrl, term: term),
      const SizedBox(height: AppDimensions.space16),
      AppField.decimal(
        label: context.tr('Interest % per month'),
        hint: context.tr('e.g. 0.99'),
        helper: context.tr(
          'Flat rate on the original purchase. Unlisted months have 0% interest.',
        ),
        controller: item.rateCtrl,
        maxLength: 5,
        textInputAction: TextInputAction.done,
      ),
    ],
  );
}

class _FeeCard extends StatelessWidget {
  final int index, term, minorUnit;
  final FeeForm fee;
  final String symbol;
  final VoidCallback onRemove;

  const _FeeCard({
    super.key,
    required this.index,
    required this.fee,
    required this.term,
    required this.symbol,
    required this.minorUnit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: fee.changes,
      builder: (context, _) {
        final count = (fee.to - fee.from + 1).clamp(0, 600);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormFieldHeader(
              label: context.tr('Fee {0}', [index + 1]),
              onClose: onRemove,
            ),
            if (count > 0 && fee.fee.value > 0) ...[
              MoneyText(
                '$count × ${_formatCurrency(fee.fee.value, symbol, minorUnit)}',
                symbol: symbol,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
            ],
            _MonthRangeFields(from: fee.fromCtrl, to: fee.toCtrl, term: term),
            const SizedBox(height: AppDimensions.space16),
            AppField.currency(
              label: context.tr('Fee per month'),
              helper: context.tr(
                'This fee applies each month in the selected range.',
              ),
              amountPad: fee.pad,
              currencySymbol: symbol,
              textInputAction: TextInputAction.done,
            ),
          ],
        );
      },
    );
  }
}

class _MonthRangeFields extends StatelessWidget {
  const _MonthRangeFields({
    required this.from,
    required this.to,
    required this.term,
  });

  final TextEditingController from, to;
  final int term;

  @override
  Widget build(BuildContext context) => FormFieldPair(
    leading: AppField.number(
      label: context.tr('From month'),
      hint: context.tr('e.g. {0}', [1]),
      isRequired: true,
      controller: from,
      maxLength: 2,
      validator: (value) {
        final month = int.tryParse(value ?? '');
        return month == null || month < 1 || month > term
            ? context.tr('1 to {0}', [term])
            : null;
      },
    ),
    trailing: AppField.number(
      label: context.tr('To month'),
      hint: context.tr('e.g. {0}', [term]),
      isRequired: true,
      controller: to,
      maxLength: 2,
      validator: (value) {
        final month = int.tryParse(value ?? '');
        final firstMonth = int.tryParse(from.text) ?? 0;
        if (month == null || month < firstMonth) {
          return context.tr('Min. {0}', [firstMonth]);
        }
        if (month > term) return context.tr('Max. {0}', [term]);
        return null;
      },
    ),
  );
}

class _Preview extends StatelessWidget {
  final TransactionFormData form;
  final String symbol;
  final int minorUnit;
  const _Preview({
    required this.form,
    required this.symbol,
    required this.minorUnit,
  });

  void _revealRow(Object row) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = GlobalObjectKey(row).currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: AppMotion.transitionFor(context),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.extra.primaryAction;
    final gray = context.colors.onSurfaceVariant;
    final actionTint = AppColorPair(
      context.colors.secondaryContainer,
      context.colors.onSecondaryContainer,
    );
    final lines = form.installmentPreview;

    final standard = lines == null
        ? 0
        : lines.first.principal + lines.first.interest;
    final interest = lines?.fold<int>(0, (s, l) => s + l.interest) ?? 0;
    final fees = lines?.fold<int>(0, (s, l) => s + l.fee) ?? 0;
    final extra = interest + fees;
    final total = form.amount.value + extra;

    Widget row(String label, int value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.only(top: AppDimensions.space8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: context.text.bodySmall?.copyWith(
                color: bold ? context.colors.onSurface : gray,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          MoneyText(
            _formatCurrency(value, symbol, minorUnit),
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurface,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return FormFieldSurface(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    context.tr('Standard monthly payment'),
                    style: context.text.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                MoneyText(
                  _formatCurrency(standard, symbol, minorUnit),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.space8),
            const Divider(height: 1),
            if (lines == null) ...[
              const SizedBox(height: AppDimensions.space8),
              Text(
                form.amount.value <= 0
                    ? context.tr('Enter an amount to see the cost.')
                    : (form.installmentError ??
                          context.tr('Fill in the details above.')),
                style: context.text.bodySmall?.copyWith(
                  color: form.installmentError != null && form.amount.value > 0
                      ? context.extra.error.foreground
                      : gray,
                ),
              ),
            ] else ...[
              row(context.tr('Interest'), interest),
              row(context.tr('Fees'), fees),
              row(context.tr('Additional cost'), extra, bold: true),
              row(context.tr('Total to pay'), total, bold: true),
              const SizedBox(height: AppDimensions.space8),
              Text(
                context.tr(
                  'Fees are added only in the months you set. '
                  'Other months use the standard amount.',
                ),
                style: context.text.bodySmall?.copyWith(color: gray),
              ),
            ],
            const SizedBox(height: AppDimensions.space16),
            const Divider(height: 1),
            const SizedBox(height: AppDimensions.space8),
            FormFieldPair.actions(
              leading: OptionalAction(
                label: 'interest',
                showLabel: true,
                icon: PhosphorIconsBold.percent,
                tint: actionTint,
                onPressed: form.canAddInterest
                    ? () {
                        FocusScope.of(context).unfocus();
                        form.addInterest();
                        _revealRow(form.interests.last);
                      }
                    : null,
              ),
              trailing: OptionalAction(
                label: 'fee',
                showLabel: true,
                icon: PhosphorIconsBold.receipt,
                tint: actionTint,
                onPressed: form.canAddFee
                    ? () {
                        FocusScope.of(context).unfocus();
                        form.addFee();
                        _revealRow(form.fees.last);
                      }
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
