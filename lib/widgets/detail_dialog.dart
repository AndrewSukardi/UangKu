import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';

class DetailDialog extends StatelessWidget {
  const DetailDialog({
    super.key,
    required this.title,
    required this.content,
    this.headerAction,
    this.actionLabel,
    this.onAction,
    this.feedbackKey,
  });

  final String title;
  final Widget content;
  final Widget? headerAction;
  final String? actionLabel;
  final VoidCallback? onAction;
  final GlobalKey<AppSnackBarHostState>? feedbackKey;

  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(child: content);
    final label = actionLabel;
    final dismissStyle = AppTheme.dismissAction(context);

    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 360),
      insetPadding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space16,
        bottom: AppDimensions.space16,
      ),
      titlePadding: AppDimensions.dialogHorizontalPadding.copyWith(
        top: AppDimensions.space16,
      ),
      title: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppDimensions.touchTarget),
        child: Row(
          children: [
            Expanded(child: Text(title)),
            ?headerAction,
          ],
        ),
      ),
      contentPadding: AppDimensions.dialogHorizontalPadding.copyWith(
        top: AppDimensions.space8,
        bottom: AppDimensions.space16,
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: feedbackKey == null
            ? scroll
            : AppSnackBarHost(key: feedbackKey, child: scroll),
      ),
      actionsPadding: label == null
          ? AppDimensions.dialogFooterPadding
          // The trailing action contributes the other 16 dp to the text inset.
          : const EdgeInsetsDirectional.fromSTEB(
              AppDimensions.space24,
              0,
              AppDimensions.space8,
              AppDimensions.space16,
            ),
      buttonPadding: EdgeInsets.zero,
      actionsOverflowButtonSpacing: AppDimensions.space8,
      actions: [
        TextButton(
          style: label == null
              ? dismissStyle
              : dismissStyle.copyWith(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: AppDimensions.space8),
                  ),
                ),
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Done')),
        ),
        if (label != null)
          TextButton(
            style: AppTheme.contextualAction(context, trailing: true).copyWith(
              padding: const WidgetStatePropertyAll(
                EdgeInsetsDirectional.only(
                  start: AppDimensions.space8,
                  end: AppDimensions.space16,
                ),
              ),
            ),
            onPressed: onAction,
            child: Text(label),
          ),
      ],
    );
  }
}

class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.leadingValue,
    this.isMoney = false,
  });

  final String label;
  final String value;
  final Widget? leadingValue;
  final bool isMoney;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppDimensions.space16,
    children: [
      Expanded(
        flex: 2,
        child: Text(
          label,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(
        flex: 3,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: AppDimensions.space8,
          children: [
            ?leadingValue,
            Flexible(
              child: Text.rich(
                isMoney ? moneySpan(context, value) : TextSpan(text: value),
                textAlign: TextAlign.end,
                style: context.text.labelMedium,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
