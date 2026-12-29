import 'package:flutter/material.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/services/receipt_parser.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

Future<void> reviewReceipt(
  BuildContext context, {
  required String text,
  required TransactionFormData form,
  required Iterable<Category> categories,
  required AppTimeFormat timeFormat,
}) async {
  final currency = form.walletCurrency ?? 'IDR';
  final details = parseReceipt(
    text,
    currency: currency,
    minorUnit: form.sourceMinorUnit,
    currentDate: form.date,
  );
  final category = categories
      .where((c) => c.name == details.category)
      .firstOrNull;
  final description = String.fromCharCodes(text.runes.take(500));
  final excerpt = description.length <= 500
      ? description
      : description
            .substring(0, 500)
            .replaceFirst(RegExp(r'[\uD800-\uDBFF]$'), '');
  final choices =
      <({String label, String value, bool checked, VoidCallback apply})>[
        if (details.amountMinor case final amount?)
          (
            label: context.tr('Amount'),
            value: formatMoney(amount, form.sourceMinorUnit, currency),
            checked: form.amount.value == 0,
            apply: () => form.setReceiptAmount(amount),
          ),
        if (details.merchant case final merchant?)
          (
            label: context.tr('Title'),
            value: merchant,
            checked: (form.note ?? '').trim().isEmpty,
            apply: () => form.setNote(merchant),
          ),
        if (details.date case final date?)
          (
            label: context.tr('Date and time'),
            value: timeFormat.dateAndTime(date),
            checked: true,
            apply: () => form.dateField.value = date,
          ),
        if (category != null)
          (
            label: context.tr('Category'),
            value: category.displayName,
            checked: form.categoryId == null,
            apply: () => form.setCategory(category.id),
          ),
        (
          label: context.tr('Description'),
          value: excerpt,
          checked: false,
          apply: () => form.description = excerpt,
        ),
      ];
  final selected = {
    for (final item in choices)
      if (item.checked) item,
  };
  final confirmed = await showPickerSheet<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => PickerSheetBody(
        title: context.tr('Review receipt'),
        footer: Padding(
          padding: AppDimensions.formHorizontalPadding.copyWith(
            top: AppDimensions.space8,
            bottom: AppDimensions.space16,
          ),
          child: ActionFooter(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.tr('Cancel')),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: Text(context.tr('Apply')),
              ),
            ],
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: AppDimensions.formHorizontalPadding,
                child: Text(
                  context.tr(
                    'Check the scan. Only selected fields will be replaced.',
                  ),
                  style: context.text.bodyMedium,
                ),
              ),
              if (details.amountMinor == null)
                Padding(
                  padding: AppDimensions.formHorizontalPadding.copyWith(
                    top: AppDimensions.space8,
                  ),
                  child: Text(
                    details.currencyMismatch
                        ? context.tr(
                            'Receipt currency differs from {0}. Check the wallet before entering the amount.',
                            [currency],
                          )
                        : context.tr(
                            'No clear total found. Enter the amount manually.',
                          ),
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.error,
                    ),
                  ),
                ),
              for (final item in choices)
                CheckboxListTile(
                  value: selected.contains(item),
                  title: Text(item.label),
                  subtitle: Text(item.value),
                  onChanged: (checked) => update(() {
                    if (checked == true) {
                      selected.add(item);
                    } else {
                      selected.remove(item);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (!context.mounted || confirmed != true) return;
  for (final item in selected) {
    item.apply();
  }
  form.fillTick.value++;
}
