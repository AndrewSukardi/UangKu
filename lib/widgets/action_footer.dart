import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/theme/app_dimensions.dart';

class PickerApplyFooter extends StatelessWidget {
  const PickerApplyFooter({super.key, required this.onApply});

  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: AppDimensions.space8,
      bottom: AppDimensions.space16,
    ),
    child: ActionFooter(
      children: [
        FilledButton(onPressed: onApply, child: Text(context.tr('Apply'))),
      ],
    ),
  );
}

class ActionFooter extends StatelessWidget {
  const ActionFooter({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => OverflowBar(
    alignment: MainAxisAlignment.end,
    overflowAlignment: OverflowBarAlignment.end,
    spacing: AppDimensions.space8,
    overflowSpacing: AppDimensions.space8,
    children: children,
  );
}
