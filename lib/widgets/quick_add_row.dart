import 'package:flutter/material.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:flutter/services.dart';

class QuickAddRow extends StatelessWidget {
  final Map<String, int> values;
  final Color accentColor;
  final bool enabled;
  final ValueChanged<int> onAdd;
  final ValueChanged<int> onSubtract;

  const QuickAddRow({
    super.key,
    required this.values,
    this.enabled = true,
    required this.accentColor,
    required this.onAdd,
    required this.onSubtract,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppDimensions.space8,
      children: [
        for (final entry in values.entries)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: accentColor,
              backgroundColor: colors.surface,
              minimumSize: const Size(48, 32),
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space8,
              ),
              tapTargetSize: MaterialTapTargetSize.padded,
              textStyle: Theme.of(context).textTheme.labelMedium,
            ),
            onPressed: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onAdd(entry.value);
                  }
                : null,
            onLongPress: enabled
                ? () {
                    HapticFeedback.mediumImpact();
                    onSubtract(entry.value);
                  }
                : null,
            child: Text('+${entry.key}'),
          ),
      ],
    );
  }
}
