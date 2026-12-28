import 'package:flutter/material.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/wallet_card.dart' show walletRupiah;

/// Animates from the previous value to the new one (starts from 0 the first time).
class CountUpText extends StatelessWidget {
  final int value;
  final TextStyle? style;
  final Duration duration;

  const CountUpText({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        end: value.toDouble(),
      ), // begin = 0 first, then last value
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => MoneyText(
        walletRupiah.format(v.round()),
        symbol: 'Rp',
        maxLines: 1,
        style: style,
      ),
    );
  }
}
