import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/features/page/loans.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/category.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/features/target/target_page.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

class _QuickAddItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Future<void> Function(BuildContext) open;

  const _QuickAddItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.open,
  });
}

class QuickAddSheet extends StatelessWidget {
  const QuickAddSheet({super.key});

  static Future<void> show(BuildContext context) async {
    final item = await showPickerSheet<_QuickAddItem>(
      context: context,
      builder: (_) => const QuickAddSheet(),
    );
    if (context.mounted && item != null) await item.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      _QuickAddItem(
        title: context.tr('Add Transaction'),
        subtitle: context.tr('Record an expense or income'),
        icon: PhosphorIconsRegular.receipt,
        open: TransactionPage.open,
      ),
      _QuickAddItem(
        title: context.tr('Loans'),
        subtitle: context.tr('View loans and record repayments'),
        icon: PhosphorIconsRegular.handCoins,
        open: LoansPage.open,
      ),
      _QuickAddItem(
        title: context.tr('Add Category'),
        subtitle: context.tr('Organize expenses and income'),
        icon: PhosphorIconsRegular.tag,
        open: (context) async {
          await CategoryPage.open(
            context,
            openBudget: (item) =>
                TargetPage.openBudget(context, category: item),
          );
        },
      ),
      _QuickAddItem(
        title: context.tr('Set New Budget'),
        subtitle: context.tr('Set a spending limit'),
        icon: PhosphorIconsRegular.piggyBank,
        open: TargetPage.openBudget,
      ),
      _QuickAddItem(
        title: context.tr('Add Wallet'),
        subtitle: context.tr('Cash, bank, e-wallet or credit card'),
        icon: PhosphorIconsRegular.wallet,
        open: (c) => WalletPage.open(c),
      ),
    ];

    final theme = Theme.of(context);

    return PickerSheetBody(
      title: context.tr('Quick add'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppDimensions.space16),
        child: Padding(
          padding: AppDimensions.formHorizontalPadding,
          child: Column(
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index > 0) const Divider(height: 1),
                Pressable.feedback(
                  child: ListTile(
                    leading: SizedBox(
                      width: AppDimensions.touchTarget,
                      child: Icon(
                        item.icon,
                        size: AppDimensions.iconSize,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    title: Text(
                      item.title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                      ),
                    ),
                    subtitle: Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall,
                    ),
                    horizontalTitleGap: AppDimensions.space8,

                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.space8,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppDimensions.controlRadius,
                    ),
                    onTap: () => Navigator.pop(context, item),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
