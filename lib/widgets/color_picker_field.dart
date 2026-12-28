import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/color_picker.dart';
import 'package:UangKu/widgets/form_field_surface.dart';

class ColorPickerField extends StatelessWidget {
  const ColorPickerField({
    super.key,
    required this.label,
    required this.defaultHex,
    required this.selectedHex,
    required this.onChanged,
    required this.isRequired,
  });

  final String label;
  final String defaultHex;
  final String? selectedHex;
  final ValueChanged<String?> onChanged;
  final bool isRequired;

  Future<void> _open(BuildContext context) async {
    final choice = await showColorPickerSheet(
      context,
      title: label,
      defaultHex: defaultHex,
      selectedHex: selectedHex,
    );
    if (context.mounted && choice != null) {
      onChanged(choice.hex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hex = selectedHex ?? defaultHex;
    return FormPickerField(
      label: label,
      value: hex,
      isRequired: isRequired,
      leading: Container(
        width: AppDimensions.iconSize,
        height: AppDimensions.iconSize,
        decoration: BoxDecoration(
          color: parseHexColor(hex),
          shape: BoxShape.circle,
        ),
      ),
      onPressed: () => _open(context),
    );
  }
}
