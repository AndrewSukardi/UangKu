import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/segmented_tab_track.dart';

enum FormTypeTabsAppearance { standard, pill }

class FormTypeTabs<T> extends StatelessWidget {
  const FormTypeTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.icons = const {},
    this.singleLine = false,
    this.notifyOnReselect = false,
    this.overlayColor,
    this.appearance = FormTypeTabsAppearance.pill,
    this.disabled = const {},
  });

  final Map<T, String> labels;
  final T selected;
  final ValueChanged<T> onSelected;
  final Map<T, IconData> icons;
  final bool singleLine;
  final bool notifyOnReselect;
  final WidgetStateProperty<Color?>? overlayColor;
  final FormTypeTabsAppearance appearance;
  final Set<T> disabled;

  @override
  Widget build(BuildContext context) {
    final selectedIndex = disabled.contains(selected)
        ? -1
        : labels.keys.toList(growable: false).indexOf(selected);
    final colors = context.colors;
    final pill = appearance == FormTypeTabsAppearance.pill;
    final shape = pill
        ? const StadiumBorder()
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppDimensions.space8 + AppDimensions.space4),
            ),
          );
    final labelStyle = context.text.labelMedium;
    return RaisedSurface(
      color: colors.surface,
      shape: shape.copyWith(side: BorderSide(color: colors.outlineVariant)),
      child: SegmentedTabTrack(
        selectedIndex: selectedIndex,
        indicatorShape: pill ? shape : null,
        indicatorRadius: const BorderRadius.all(
          Radius.circular(AppDimensions.space8),
        ),
        children: [
          for (final MapEntry(key: value, value: label) in labels.entries)
            Semantics(
              selected: value == selected && !disabled.contains(value),
              child: TextButton.icon(
                icon: icons.containsKey(value) ? Icon(icons[value]) : null,
                label: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: singleLine ? 1 : null,
                  overflow: singleLine ? TextOverflow.ellipsis : null,
                ),
                style: TextButton.styleFrom(
                  shape: shape,
                  disabledForegroundColor: context.extra.disabledForeground,
                  foregroundColor: value == selected
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                  minimumSize: const Size(0, AppDimensions.touchTarget),
                  padding: EdgeInsets.all(
                    pill ? AppDimensions.space8 : AppDimensions.space4,
                  ),
                  iconSize: AppDimensions.iconSize,
                  textStyle: labelStyle?.copyWith(
                    fontWeight: value == selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ).copyWith(overlayColor: overlayColor),
                onPressed: disabled.contains(value)
                    ? null
                    : () {
                        if (value != selected || notifyOnReselect) {
                          onSelected(value);
                        }
                      },
              ),
            ),
        ],
      ),
    );
  }
}
