import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/wallet_card.dart';

void main() {
  test('signs precede currency and respect minor units', () {
    expect(formatMoney(-80000, 0, 'Rp'), '- Rp 80.000');
    expect(formatMoney(80000, 0, 'Rp', showPlus: true), '+ Rp 80.000');
    expect(formatMoney(0, 0, 'Rp', showPlus: true), 'Rp 0');
    expect(formatMoney(-125, 2, r'NZ $'), r'- NZ $ 1,25');
  });

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('currency prefixes in ${theme.brightness.name} mode', (
      tester,
    ) async {
      const custom = r'NZ $ 2,50 of NZ $ 10,00';
      const signed = '− Rp 8.100';
      const balance = 'USD -124,50';
      final digits = theme.textTheme.titleSmall!.copyWith(
        color: theme.colorScheme.error,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                WalletCard.deck(
                  type: WalletType.cash,
                  color: theme.colorScheme.primary,
                  name: 'Savings',
                  value: -12450,
                  formattedBalance: balance,
                ),
                MoneyText(signed, style: digits),
                MoneyText(
                  custom,
                  symbol: r'NZ $',
                  style: theme.textTheme.bodyMedium,
                ),
                const MoneyText('••••••', semanticsLabel: 'Balance hidden'),
              ],
            ),
          ),
        ),
      );

      for (final value in ['- USD 124,50', '- Rp 8.100', custom]) {
        final text = tester.widget<Text>(find.text(value));
        final span = text.textSpan! as TextSpan;
        expect(span.text, value);
        expect(span.style, text.style);
        expect(span.children, isNull);
      }
      expect(tester.widget<Text>(find.text('- Rp 8.100')).style, digits);
      expect(find.bySemanticsLabel('Balance hidden'), findsOneWidget);
    });
  }
}
