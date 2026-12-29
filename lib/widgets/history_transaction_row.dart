import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/history_tile.dart';

class HistoryTransactionRow extends StatelessWidget {
  const HistoryTransactionRow({
    super.key,
    required this.entry,
    required this.walletId,
    required this.title,
    required this.detail,
    required this.amount,
    this.received,
  });

  final TransactionDetails<Wallet?> entry;
  final int? walletId;
  final String title;
  final String detail;
  final String amount;
  final String? received;

  @override
  Widget build(BuildContext context) {
    final transfer = entry.tx.type == TxType.transfer;
    final (direction, accent) = switch (entry.incomingFor(walletId)) {
      true => (context.tr('Incoming'), context.extra.success),
      false => (context.tr('Outgoing'), context.extra.error),
      null => (context.tr('Transfer'), context.extra.lavender),
    };
    return HistoryTile(
      date: entry.tx.occurredAtDate,
      icon: TransactionIcon(
        entry: entry,
        accent: transfer ? context.extra.aqua : accent,
        size: HistoryTile.iconSize,
      ),
      title: title,
      detail: Text(
        detail == title ? entry.walletName : detail,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      amount: amount,
      amountLabel: '$direction $amount',
      amountColor: accent.foreground,
      received: received,
    );
  }
}
