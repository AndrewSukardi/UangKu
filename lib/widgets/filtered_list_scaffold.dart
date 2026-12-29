import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';

class FilteredListScaffold extends StatelessWidget {
  const FilteredListScaffold({
    super.key,
    required this.title,
    required this.filterTooltip,
    required this.filtered,
    required this.onFilter,
    required this.child,
  });

  final String title, filterTooltip;
  final bool filtered;
  final VoidCallback onFilter;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: context.glass == null
          ? colors.primaryContainer
          : Colors.transparent,
      appBar: AppBar(
        title: Text(title),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        backgroundColor: context.glass == null
            ? colors.primaryContainer
            : Colors.transparent,
        foregroundColor: colors.onPrimaryContainer,
        scrolledUnderElevation: 0,
        leading: const BackButton(),
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          IconButton(
            tooltip: filterTooltip,
            onPressed: onFilter,
            isSelected: filtered,
            icon: const Icon(PhosphorIconsRegular.funnel),
            selectedIcon: const Icon(PhosphorIconsFill.funnel),
          ),
        ],
      ),
      body: SafeArea(top: false, bottom: false, child: child),
    );
  }
}
