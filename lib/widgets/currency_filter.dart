import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';

/// A null selection shows every currency in its own group.
class CurrencyFilter extends StatelessWidget {
  const CurrencyFilter({
    super.key,
    this.allLabel = 'All',
    required this.codes,
    required this.selected,
    required this.onChanged,
  });

  final String allLabel;
  final List<String> codes;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = AppTheme.sectionButton(context);
    final activeStyle = style.copyWith(
      backgroundColor: WidgetStatePropertyAll(colors.primaryContainer),
      foregroundColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
      side: WidgetStatePropertyAll(BorderSide(color: colors.primary)),
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(
        context.text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
    return Wrap(
      spacing: AppDimensions.space8,
      children: [
        for (final code in <String?>[null, ...codes])
          Semantics(
            selected: selected == code,
            inMutuallyExclusiveGroup: true,
            child: ElevatedButton(
              style: selected == code ? activeStyle : style,
              onPressed: () => onChanged(code),
              child: Text(code ?? context.tr(allLabel)),
            ),
          ),
      ],
    );
  }
}

class CurrencyHeading extends StatelessWidget {
  const CurrencyHeading({super.key, required this.code, this.name});

  final String code;
  final String? name;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text.rich(
      TextSpan(
        text: code,
        children: [
          if (name != null && name != code)
            TextSpan(
              text: ' · $name',
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
      style: context.text.titleMedium,
    ),
  );
}
