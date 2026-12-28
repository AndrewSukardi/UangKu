import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';

class RepeatCard extends StatelessWidget {
  final TransactionFormData form;
  const RepeatCard({super.key, required this.form});

  static Map<String, String> get _frequencies => {
    RecurFreq.daily: tr('Daily'),
    RecurFreq.weekly: tr('Weekly'),
    RecurFreq.monthly: tr('Monthly'),
    RecurFreq.yearly: tr('Yearly'),
  };

  Widget _everyRow(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppDimensions.space8,
    children: [
      Text(context.tr('Every'), style: context.text.bodyMedium),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr('Decrease repeat interval'),
            onPressed: form.repeatEvery > 1
                ? () => form.setRepeatEvery(form.repeatEvery - 1)
                : null,
            icon: const Icon(
              PhosphorIconsBold.minus,
              size: AppDimensions.iconSize,
            ),
          ),
          Text(
            '${form.repeatEvery}',
            style: context.text.titleMedium?.copyWith(
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          IconButton(
            tooltip: context.tr('Increase repeat interval'),
            onPressed: form.repeatEvery < 99
                ? () => form.setRepeatEvery(form.repeatEvery + 1)
                : null,
            icon: const Icon(
              PhosphorIconsBold.plus,
              size: AppDimensions.iconSize,
            ),
          ),
        ],
      ),
      Text(form.repeatUnitLabel, style: context.text.bodyMedium),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormFieldHeader(
            label: context.tr('Repeat'),
            onClose: () => form.setRepeat(false),
          ),
          FormFieldSurface(
            child: Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormTypeTabs(
                    labels: _frequencies,
                    selected: form.repeatFrequency,
                    onSelected: form.setRepeatFrequency,
                  ),
                  _everyRow(context),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.space16),
          AppField.date(
            key: const ValueKey('repeat-end'),
            label: context.tr('Ends on'),
            hint: context.tr('Never ends'),
            date: form.repeatEnd,
            firstDate: form.date,
            lastDate: DateTime(2100),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            form.repeatSummary,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
