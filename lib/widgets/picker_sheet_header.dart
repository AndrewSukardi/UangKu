import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/picker_sheet.dart';

/// A fixed title with an independently scrolling body for non-searchable sheets.
class PickerSheetBody extends StatelessWidget {
  const PickerSheetBody({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.footer,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PickerSheetHeader(title: title, subtitle: subtitle),
      Flexible(child: child),
      ?footer,
    ],
  );
}

class PickerGrabHandle extends StatelessWidget {
  const PickerGrabHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      width: AppDimensions.space32 + AppDimensions.space8,
      height: AppDimensions.space4,
      decoration: BoxDecoration(
        color: context.colors.outline,
        borderRadius: AppDimensions.controlRadius,
      ),
    ),
  );
}

class PickerSheetHeader extends StatelessWidget {
  const PickerSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final sheet = PickerExpansion.of(context);
    final t = sheet?.progress ?? 0;
    final alignment = AlignmentDirectional(-1 + t, 0);
    final textAlign = t == 1 ? TextAlign.center : TextAlign.start;
    // Align the compact title and visible + with the content inside each row.
    const iconPadding =
        (AppDimensions.touchTarget - AppDimensions.iconSize) / 2;
    final compactPadding = EdgeInsetsDirectional.only(
      start: AppDimensions.space16,
      end: AppDimensions.space16 - (trailing == null ? 0 : iconPadding),
    );
    final titleStyle = TextStyle.lerp(
      context.text.headlineSmall,
      context.text.titleMedium,
      t,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: sheet?.toggle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t < 1)
            ClipRect(
              child: Align(
                heightFactor: 1 - t,
                child: Opacity(opacity: 1 - t, child: const PickerGrabHandle()),
              ),
            ),
          Padding(
            padding: AppDimensions.formHorizontalPadding
                .copyWith(
                  top: AppDimensions.space4 * t,
                  bottom: AppDimensions.space8,
                )
                .add(compactPadding * (1 - t)),
            child: Row(
              children: [
                if (t > 0)
                  ClipRect(
                    child: Align(
                      widthFactor: t,
                      child: Opacity(opacity: t, child: const CloseButton()),
                    ),
                  ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: AppDimensions.space4,
                    children: [
                      Align(
                        alignment: alignment,
                        child: Semantics(
                          header: true,
                          hint: t == 1
                              ? context.tr('Collapse sheet')
                              : context.tr('Expand sheet'),
                          child: Text(
                            title,
                            textAlign: textAlign,
                            style: titleStyle,
                          ),
                        ),
                      ),
                      if (subtitle != null)
                        Align(
                          alignment: alignment,
                          child: Text(
                            subtitle!,
                            textAlign: textAlign,
                            style: context.text.bodySmall?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Balance the leading close button even without an add action.
                trailing ?? SizedBox(width: AppDimensions.touchTarget * t),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PickerCloseButton extends StatelessWidget {
  const PickerCloseButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
    onPressed: () => Navigator.of(context).pop(),
    padding: const EdgeInsets.all(AppDimensions.space4),
    constraints: const BoxConstraints.tightFor(
      width: AppDimensions.touchTarget,
      height: AppDimensions.touchTarget,
    ),
    icon: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          PhosphorIconsBold.x,
          color: context.colors.onSurface,
          size: AppDimensions.iconSize,
        ),
      ),
    ),
  );
}

class PickerSheetAddButton extends StatelessWidget {
  const PickerSheetAddButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    icon: const Icon(PhosphorIconsBold.plus, size: AppDimensions.iconSize),
    onPressed: onPressed,
  );
}
