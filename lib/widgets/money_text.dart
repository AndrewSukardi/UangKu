import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';

/// Amount inputs keep a smaller, muted prefix as the digits change.
TextStyle? currencyPrefixStyle(BuildContext context) =>
    context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant);

/// Displays signs, currency and digits as one run with the same typography.
/// Pass [symbol] explicitly when the text includes prose or multiple amounts.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.value, {
    super.key,
    this.symbol,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.semanticsLabel,
  });

  final String value;
  final String? symbol;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Text.rich(
    moneySpan(context, value, symbol: symbol, style: style),
    style: style,
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
    semanticsLabel: semanticsLabel,
  );
}

final _sign = RegExp(r'^[+−-] *');

TextSpan moneySpan(
  BuildContext context,
  String value, {
  String? symbol,
  TextStyle? style,
}) {
  // Preformatted balances can arrive as "-Rp 100" or "Rp -100".
  if (value.contains('-') || value.contains('−') || value.contains('+')) {
    final separator = value.lastIndexOf(' ');
    final prefix =
        symbol ?? (separator > 0 ? value.substring(0, separator) : '');
    if (prefix.isNotEmpty) {
      value = value
          .replaceAll('$prefix -', '- $prefix ')
          .replaceAll('$prefix −', '- $prefix ')
          .replaceAll('$prefix +', '+ $prefix ');
    }
    value = value.replaceFirstMapped(
      _sign,
      (m) => m[0]!.startsWith('+') ? '+ ' : '- ',
    );
  }
  return TextSpan(text: value, style: style);
}
