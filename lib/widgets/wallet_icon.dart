import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/converters.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_icon.dart';

class WalletSymbol extends StatelessWidget {
  const WalletSymbol({
    super.key,
    required this.type,
    this.size = AppDimensions.iconSize,
  });

  final WalletType? type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final glyph = switch (type) {
      WalletType.cash => CategoryGlyph.income,
      WalletType.bank => CategoryGlyph.bank,
      WalletType.ewallet => CategoryGlyph.mobile,
      WalletType.creditCard => CategoryGlyph.card,
      WalletType.savings => CategoryGlyph.savings,
      WalletType.investment => CategoryGlyph.investment,
      WalletType.other || null => null,
    };
    if (glyph != null) return CategoryEmoji(glyph: glyph, size: size);

    return PhosphorIcon(
      PhosphorIconsDuotone.treasureChest,
      color: context.extra.peach.foreground,
      duotoneSecondaryColor: context.extra.warning.foreground,
      duotoneSecondaryOpacity: 0.45,
      size: size,
    );
  }
}

AppColorPair walletAccent(BuildContext context, WalletType type) =>
    switch (type) {
      WalletType.creditCard => context.extra.lavender,
      WalletType.bank => context.extra.blue,
      WalletType.ewallet => context.extra.peach,
      _ => context.extra.mint,
    };

class WalletIcon extends StatelessWidget {
  const WalletIcon({
    super.key,
    required this.type,
    this.background,
    this.size = 48,
  }) : _plain = false;

  const WalletIcon.plain({
    super.key,
    required this.type,
    this.size = AppDimensions.touchTarget,
  }) : background = null,
       _plain = true;

  final WalletType? type;
  final Color? background;
  final double size;
  final bool _plain;

  @override
  Widget build(BuildContext context) {
    final symbol = WalletSymbol(type: type, size: size * 0.5);
    if (_plain) {
      return SizedBox.square(dimension: size, child: Center(child: symbol));
    }

    return IconBadge(
      background:
          background ??
          (type == null
              ? context.colors.primaryContainer
              : walletAccent(context, type!).container),
      size: size,
      child: symbol,
    );
  }
}
