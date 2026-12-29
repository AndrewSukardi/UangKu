import 'package:flutter/material.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';

/// A required choice with an icon above each short label.
class FormChoiceGrid<T extends Object> extends StatelessWidget {
  const FormChoiceGrid({
    super.key,
    required this.label,
    required this.options,
    required this.iconBuilder,
    required this.selected,
    required this.onSelected,
    this.descriptions = const {},
  });

  final String label;
  final Map<T, String> options;
  final Widget Function(T) iconBuilder;
  final T selected;
  final ValueChanged<T> onSelected;
  final Map<T, String> descriptions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FormFieldHeader(label: label, isRequired: true),
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = AppDimensions.space8;
          final scaler = MediaQuery.textScalerOf(context);
          final cols = constraints.maxWidth >= scaler.scale(280) ? 4 : 2;
          final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final entry in options.entries)
                SizedBox(
                  width: width,
                  child: _tile(entry.key, entry.value, scaler),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _tile(T value, String title, TextScaler scaler) {
    final tile = ChoiceTile(
      key: ValueKey(value),
      asField: true,
      selected: selected == value,
      onTap: () => onSelected(value),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppDimensions.space4,
        children: [
          iconBuilder(value),
          SizedBox(
            height: scaler.scale(AppDimensions.space16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(title, style: AppTypography.scale.labelSmall),
            ),
          ),
        ],
      ),
    );
    final description = descriptions[value];
    return description == null
        ? tile
        : Tooltip(message: description, child: tile);
  }
}

class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    this.asField = false,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final bool asField;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AppDimensions.space16));
    final style = asField
        ? FormFieldSurface.pickerStyle(context)
        : TextButton.styleFrom(
            minimumSize: const Size(0, AppDimensions.touchTarget),
            foregroundColor: context.colors.onSurface,
            backgroundColor: context.colors.surfaceContainer,
          );
    final button = TextButton(
      // Avoid clipping the rounded outline a second time at fractional pixels.
      clipBehavior: Clip.none,
      style: AppTheme.choiceStyle(context, style, selected: selected).copyWith(
        backgroundBuilder: asField
            ? null
            : context.glass?.buttonLayer(
                shape: const RoundedRectangleBorder(borderRadius: radius),
              ),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.all(AppDimensions.space8),
        ),
      ),
      onPressed: onTap,
      child: child,
    );
    return Semantics(
      selected: selected,
      child: asField
          ? FormFieldSurface(borderRadius: radius, child: button)
          : button,
    );
  }
}
