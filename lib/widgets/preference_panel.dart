import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';

class PreferenceHeading extends StatelessWidget {
  const PreferenceHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: context.text.labelLarge?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

class PreferencePanel extends StatelessWidget {
  const PreferencePanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: AppDimensions.cardRadius,
      side: BorderSide(color: context.colors.outlineVariant),
    );
    final glass = context.theme.extension<GlassStyle>();
    if (glass != null) {
      return GlassPanel(style: glass, shape: shape, child: child);
    }
    return Material(
      color: context.colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class PreferenceRow extends StatelessWidget {
  const PreferenceRow({
    super.key,
    required this.title,
    required this.leading,
    this.value,
    this.onTap,
  });

  final String title;
  final Widget leading;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ListTile(
      enabled: onTap != null || value != null,
      onTap: onTap,
      minTileHeight: AppDimensions.touchTarget,
      horizontalTitleGap: AppDimensions.space8,
      contentPadding: AppDimensions.formHorizontalPadding,
      leading: leading,
      title: Text(title, style: context.text.titleSmall),
      trailing: onTap == null && value == null
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppDimensions.space4,
                children: [
                  if (value case final value?)
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (onTap != null)
                    const Icon(
                      PhosphorIconsRegular.caretRight,
                      size: AppDimensions.space16,
                    ),
                ],
              ),
            ),
    ),
  );
}
