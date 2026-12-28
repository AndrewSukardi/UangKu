import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';

/// Shared layout for transactions, balance adjustments and scheduled payments.
class HistoryTile extends ConsumerWidget {
  const HistoryTile({
    super.key,
    this.date,
    required this.icon,
    required this.title,
    required this.detail,
    required this.amount,
    required this.amountColor,
    this.amountLabel,
    this.received,
  });

  static const iconSize = AppDimensions.space32 + AppDimensions.space8;
  static const _gap = AppDimensions.space8 + AppDimensions.space4;

  final DateTime? date;
  final Widget icon, detail;
  final String title, amount;
  final Color amountColor;
  final String? amountLabel, received;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(timeFormatProvider);
    final secondary = context.text.bodySmall!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final values = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText(
            amount,
            semanticsLabel: amountLabel,
            textAlign: TextAlign.end,
            style: context.text.titleSmall?.copyWith(color: amountColor),
          ),
        ),
        if (received case final value?)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: MoneyText(value, style: context.text.bodySmall),
          ),
        if (date case final time?)
          Text(
            format.format(time),
            semanticsLabel: format.dateAndTime(time),
            style: secondary,
            textAlign: TextAlign.end,
          ),
      ],
    );
    return Padding(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: _gap,
        bottom: _gap,
      ),
      child: Row(
        children: [
          icon,
          const SizedBox(width: _gap),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                // Leave room for both columns at the user's preferred text size.
                final titleStyle = context.text.titleSmall!;
                final stack =
                    bounds.maxWidth <
                    MediaQuery.textScalerOf(
                          context,
                        ).scale(titleStyle.fontSize!) *
                        12;
                final labels = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: titleStyle,
                      maxLines: stack ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    DefaultTextStyle(style: secondary, child: detail),
                  ],
                );
                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDimensions.space4,
                    children: [labels, values],
                  );
                }
                return Row(
                  spacing: AppDimensions.space8,
                  crossAxisAlignment: date == null
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    Expanded(child: labels),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: bounds.maxWidth / 2,
                      ),
                      child: values,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
