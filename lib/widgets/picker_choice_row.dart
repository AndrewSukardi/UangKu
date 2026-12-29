import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/reveal.dart';

/// Selection and secondary actions have distinct touch targets.
class PickerChoiceRow extends StatelessWidget {
  const PickerChoiceRow({
    super.key,
    this.leading,
    required this.title,
    required this.onTap,
    this.detail,
    this.selected,
    this.multiSelect = false,
    this.showSelectionIcon = true,
    this.trailing,
    this.accent,
    this.selectionColors,
  });

  static const iconDiameter = AppDimensions.space32 + AppDimensions.space8;
  static const minHeight = AppDimensions.controlHeight + AppDimensions.space8;
  static const inset = AppDimensions.space16;

  final Widget title;
  final Widget? leading, detail, trailing;
  final bool? selected;
  final bool multiSelect;
  final bool showSelectionIcon;
  final Color? accent;
  final AppColorPair? selectionColors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = selected == true;
    final glass = context.glass;
    final primary =
        context.theme.extension<ExtraColors>()?.primaryAction ?? colors.primary;
    final selection = active ? selectionColors : null;
    final highlight = selection?.foreground ?? accent ?? primary;
    final choice = Semantics(
      selected: multiSelect ? null : selected,
      checked: multiSelect ? selected : null,
      button: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minHeight),
        child: InkWell(
          borderRadius: AppDimensions.controlRadius,
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          overlayColor: Pressable.focusOverlay(context.theme.focusColor),
          child: Pressable.feedback(
            pressedScale: 0.98,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                inset,
                AppDimensions.space8,
                trailing == null ? inset : 0,
                AppDimensions.space8,
              ),
              child: Row(
                spacing: AppDimensions.space8 + AppDimensions.space4,
                children: [
                  if (leading case final leading?)
                    Container(
                      width: iconDiameter,
                      height: iconDiameter,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.outlineVariant),
                        color: glass?.inset ?? AppSurface.overlay(colors),
                      ),
                      child: IconTheme.merge(
                        data: IconThemeData(
                          color: primary,
                          size: AppDimensions.iconSize,
                        ),
                        child: leading,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle(
                          style: context.text.titleSmall!.copyWith(
                            color: selection?.onContainer ?? colors.onSurface,
                          ),
                          child: title,
                        ),
                        if (detail != null)
                          DefaultTextStyle(
                            style: context.text.bodySmall!.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            child: detail!,
                          ),
                      ],
                    ),
                  ),
                  if (showSelectionIcon && (active || multiSelect))
                    Icon(
                      active
                          ? PhosphorIconsFill.checkCircle
                          : PhosphorIconsRegular.circle,
                      color: active ? highlight : colors.onSurfaceVariant,
                      size: AppDimensions.iconSize,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final body = trailing == null
        ? choice
        : Row(
            children: [
              Expanded(child: choice),
              trailing!,
              const SizedBox(width: AppDimensions.space8),
            ],
          );
    final shape = RoundedRectangleBorder(
      borderRadius: AppDimensions.controlRadius,
      side: BorderSide(color: active ? highlight : colors.outlineVariant),
    );
    final selectedColor = selection?.container ?? colors.primaryContainer;
    return Material(
      color: active
          ? glass != null && selection != null
                ? selectedColor.withAlpha(194)
                : selectedColor
          : colors.surfaceContainerLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: glass == null
          ? body
          : GlassFinish(
              shape: shape.copyWith(side: BorderSide.none),
              rim: active ? highlight : glass.rim,
              child: body,
            ),
    );
  }
}

class PickerChoiceList extends StatelessWidget {
  const PickerChoiceList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.hasFooter = false,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool hasFooter;

  @override
  Widget build(BuildContext context) => ListView.separated(
    primary: false,
    shrinkWrap: true,
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: AppDimensions.space8,
      bottom: hasFooter ? AppDimensions.space8 : AppDimensions.space24,
    ),
    itemCount: itemCount,
    separatorBuilder: (_, _) => const SizedBox(height: AppDimensions.space8),
    itemBuilder: revealItems(itemBuilder),
  );
}
