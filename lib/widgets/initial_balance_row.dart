import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/history_tile.dart';

class InitialBalanceRow extends StatelessWidget {
  const InitialBalanceRow({
    super.key,
    required this.opening,
    required this.currency,
  });

  final WalletOpening opening;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final accent = context.extra.aqua;
    return HistoryTile(
      date: opening.time,
      icon: IconBadge(
        size: HistoryTile.iconSize,
        background: accent.container,
        child: Icon(PhosphorIconsRegular.wallet, color: accent.onContainer),
      ),
      title: context.tr('Initial balance'),
      detail: Text(opening.wallet.name),
      amount: formatMoney(
        opening.amountMinor,
        currency.minorUnit,
        currency.symbol,
        showPlus: true,
      ),
      amountColor: context.colors.onSurface,
    );
  }
}
