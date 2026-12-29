import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';

/// A compact filter with a full touch target, including the space above and below.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
    this.showCheckmark = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final Widget? icon;
  final bool showCheckmark;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      child: ElevatedButton(
        style: AppTheme.choiceStyle(
          context,
          ElevatedButton.styleFrom(
            minimumSize: const Size(AppDimensions.touchTarget, 36),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.all(AppDimensions.space8),
            shape: const StadiumBorder(),
            backgroundColor: context.controlColor,
            foregroundColor: colors.onSurface,
            textStyle: context.text.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          selected: selected,
          unselectedSide: context.glass == null
              ? AppSurface.edge(colors)
              : BorderSide.none,
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppDimensions.space4,
          children: [
            if (selected && showCheckmark)
              const Icon(PhosphorIconsBold.check, size: AppDimensions.space16)
            else
              ?icon,
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}
