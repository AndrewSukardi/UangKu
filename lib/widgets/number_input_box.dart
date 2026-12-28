import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/pressable.dart';

class NumberInputBox extends StatelessWidget {
  final String label;
  final AmountEntryController controller;
  final String? currencyCode;
  final String prefixText;
  final bool enabled;
  final GlobalKey? fieldKey;

  const NumberInputBox({
    super.key,
    required this.label,
    required this.controller,
    required this.currencyCode,
    required this.prefixText,
    this.enabled = true,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final heading = currencyCode == null ? label : '$label ($currencyCode)';
    final openPad = enabled ? () => controller.open(field: fieldKey) : null;
    final amountStyle = context.text.displayLarge?.copyWith(
      color: context.colors.onSurface,
      fontFeatures: AppTypography.tabularFigures,
    );

    return TapRegion(
      key: fieldKey,
      groupId: controller,
      onTapUpOutside: (_) {
        if (controller.isOpen) controller.done();
      },
      child: Semantics(
        button: enabled,
        label: enabled
            ? context.tr('{0}, required', [
                context.tr('Edit {0}', [heading]),
              ])
            : heading,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormFieldHeader(
              label: heading,
              isRequired: enabled,
              onTap: openPad,
            ),
            Pressable.feedback(
              enabled: enabled,
              child: FormFieldSurface(
                child: InkWell(
                  onTap: openPad,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.space16,
                      vertical: AppDimensions.space8,
                    ),
                    child: ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) => FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (prefixText.isNotEmpty)
                                TextSpan(
                                  text: '$prefixText ',
                                  style: currencyPrefixStyle(context),
                                ),
                              TextSpan(text: controller.displayText),
                            ],
                          ),
                          style: amountStyle,
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
