import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/number_pad.dart';

String formatRate(ManualRate quote) {
  final parts = quote.compact.split('.');
  return [groupAmountDigits(parts.first), ...parts.skip(1)].join(',');
}

class CurrencyRateField extends StatelessWidget {
  const CurrencyRateField({
    super.key,
    required this.source,
    required this.base,
    required this.pad,
    required this.saved,
    this.allowSaved = false,
  });

  final String source, base;
  final DecimalAmountPadController pad;
  final ManualRate? saved;
  final bool allowSaved;

  @override
  Widget build(BuildContext context) {
    final quote = saved;
    final reuse = allowSaved && quote != null;
    return AppField.number(
      label: context.tr('Exchange rate (1 {0} in {1})', [source, base]),
      amountPad: pad,
      isRequired: !reuse,
      hint: reuse
          ? context.tr('Saved · {0} {1}', [formatRate(quote), base])
          : null,
      helper: reuse
          ? context.tr('Leave blank to use the saved rate, or enter a new one.')
          : quote == null
          ? context.tr('Enter the value of one {0} in {1}.', [source, base])
          : context.tr('Saved rate · 1 {0} = {1} {2}', [
              source,
              formatRate(quote),
              base,
            ]),
      validator: (text) {
        if (reuse && (text == null || text.isEmpty)) return null;
        return ManualRate.parse(text ?? '') == null
            ? context.tr('Enter a positive rate')
            : null;
      },
    );
  }
}
