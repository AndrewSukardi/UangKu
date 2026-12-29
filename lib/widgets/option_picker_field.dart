import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';

class OptionPickerField<T extends Object> extends StatelessWidget {
  const OptionPickerField({
    super.key,
    this.showSelectionIcon = true,
    required this.label,
    required this.options,
    required this.value,
    this.isRequired = false,
    this.selectedLabel,
    required this.onSelected,
    this.leading,
    this.trailing,
    this.footer,
    this.optionLeading,
    this.optionDescriptions = const {},
    this.useRootNavigator = false,
    this.searchHint = 'Search options',
  });

  final String label, searchHint;
  final Map<T, String> options;
  final T value;
  final bool isRequired;
  final String? selectedLabel;
  final ValueChanged<T> onSelected;
  final Widget? leading;
  final Widget? trailing;
  final Widget? footer;
  final Widget Function(T)? optionLeading;
  final Map<T, String> optionDescriptions;
  final bool useRootNavigator;
  final bool showSelectionIcon;

  Future<void> _open(BuildContext context) async {
    var query = '';
    final picked = await showPickerSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final matches = options.entries.where((option) {
            if (query.isEmpty) return true;
            final detail = optionDescriptions[option.key] ?? '';
            return '${option.value} $detail'.toLowerCase().contains(query);
          }).toList();
          return SearchablePickerSheet(
            title: label,
            searchHint: context.tr(searchHint),
            onSearchChanged: (text) =>
                setState(() => query = text.trim().toLowerCase()),
            results: matches.isEmpty
                ? PickerEmptyState(context.tr('No results'))
                : SingleChildScrollView(
                    padding: AppDimensions.formHorizontalPadding.copyWith(
                      top: AppDimensions.space8,
                      bottom: AppDimensions.space24,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppDimensions.space8,
                      children: [
                        for (final option in matches)
                          PickerChoiceRow(
                            showSelectionIcon: showSelectionIcon,
                            key: ValueKey(option.key),
                            leading:
                                optionLeading?.call(option.key) ??
                                leading ??
                                const Icon(PhosphorIconsRegular.coins),
                            title: Text(option.value),
                            detail: optionDescriptions[option.key] == null
                                ? null
                                : Text(optionDescriptions[option.key]!),
                            selected: option.key == value,
                            onTap: () => Navigator.pop(context, option.key),
                          ),
                      ].staggered(),
                    ),
                  ),
          );
        },
      ),
    );
    if (context.mounted && picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) => FormPickerField(
    label: label,
    isRequired: isRequired,
    value: selectedLabel ?? options[value]!,
    leading: leading,
    trailing: trailing,
    footer: footer,
    onPressed: () => _open(context),
  );
}
