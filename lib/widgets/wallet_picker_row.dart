import 'package:flutter/material.dart';

import 'package:UangKu/core/database/converters.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/wallet_icon.dart';

class WalletPickerRow extends StatelessWidget {
  const WalletPickerRow({
    super.key,
    this.showSelectionIcon = true,
    required this.type,
    required this.name,
    required this.selected,
    required this.onTap,
    this.detail,
    this.multiSelect = false,
  });

  final WalletType type;
  final String name;
  final String? detail;
  final bool selected;
  final bool multiSelect;
  final VoidCallback onTap;
  final bool showSelectionIcon;

  @override
  Widget build(BuildContext context) => PickerChoiceRow(
    showSelectionIcon: showSelectionIcon,
    leading: WalletSymbol(type: type),
    title: Text(name),
    detail: detail == null ? null : Text(detail!),
    selected: selected,
    multiSelect: multiSelect,
    onTap: onTap,
  );
}
