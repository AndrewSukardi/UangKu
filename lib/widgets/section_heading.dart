import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleMedium;
    final heading = Semantics(
      header: true,
      child: detail == null
          ? Text(title, style: style)
          : Wrap(
              spacing: AppDimensions.space8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(title, style: style),
                Text(
                  detail!,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ],
            ),
    );
    if (actionLabel case final label?) {
      return LayoutBuilder(
        builder: (context, bounds) {
          final action = SectionAction(label: label, onPressed: onAction);
          if (bounds.maxWidth <
              MediaQuery.textScalerOf(context).scale(14) * 18) {
            return Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space4,
              children: [heading, action],
            );
          }
          return Row(
            spacing: AppDimensions.space8,
            children: [
              Expanded(child: heading),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bounds.maxWidth / 2),
                child: action,
              ),
            ],
          );
        },
      );
    }
    return heading;
  }
}

class SectionAction extends StatelessWidget {
  const SectionAction({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
    style: AppTheme.sectionButton(context),
    onPressed: onPressed,
    iconAlignment: IconAlignment.end,
    icon: const Icon(PhosphorIconsRegular.caretRight, size: 14),
    label: Text(label),
  );
}
