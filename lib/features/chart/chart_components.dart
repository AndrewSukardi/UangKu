import 'package:flutter/material.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

String chartMoney(int minor, Currency? unit, {bool showPlus = false}) =>
    unit == null
    ? '—'
    : formatMoney(minor, unit.minorUnit, unit.symbol, showPlus: showPlus);

class ChartSurface extends StatelessWidget {
  const ChartSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppDimensions.space16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => RaisedSurface(
    shape: RoundedRectangleBorder(
      borderRadius: AppDimensions.cardRadius,
      side: AppSurface.edge(context.colors),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class ChartNotice extends StatelessWidget {
  const ChartNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: AppDimensions.space16,
      bottom: AppDimensions.space16,
    ),
    child: Text(
      message,
      style: context.text.bodyMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

const chartBottomSpace = SliverToBoxAdapter(
  child: SizedBox(height: AppDimensions.bottomNavigationClearance),
);
