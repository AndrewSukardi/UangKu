import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';

class OptionalAction extends StatelessWidget {
  const OptionalAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.showLabel = false,
    this.tint,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool showLabel;
  final AppColorPair? tint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = WidgetStatePropertyAll(
      onPressed == null
          ? context.extra.disabledForeground
          : tint?.onContainer ?? colors.onSurfaceVariant,
    );
    final style = ButtonStyle(
      backgroundBuilder: context.glass?.buttonLayer(),
      foregroundColor: foreground,
      iconColor: foreground,
      backgroundColor: WidgetStatePropertyAll(
        onPressed == null
            ? context.extra.disabledContainer
            : tint?.container ?? context.controlColor,
      ),
      textStyle: WidgetStatePropertyAll(context.text.labelSmall),
      minimumSize: const WidgetStatePropertyAll(
        Size.square(AppDimensions.touchTarget),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppDimensions.space8 + AppDimensions.space4,
          vertical: AppDimensions.space8,
        ),
      ),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: context.extra.primaryAction, width: 2)
            : BorderSide(color: colors.outlineVariant),
      ),
    );
    final glyph = Icon(icon, size: AppDimensions.iconSize);
    return showLabel
        ? TextButton.icon(
            style: style,
            onPressed: onPressed,
            icon: glyph,
            label: Text(
              context.tr('Add {0}', [context.tr(label)]),
              textAlign: TextAlign.center,
            ),
          )
        : IconButton(
            tooltip: context.tr('Add {0}', [context.tr(label)]),
            style: style,
            onPressed: onPressed,
            icon: glyph,
          );
  }
}
