import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/reveal.dart';

class SearchablePickerSheet extends StatelessWidget {
  const SearchablePickerSheet({
    super.key,
    required this.title,
    this.tabs,
    this.trailing,
    this.showSearch = true,
    this.searchController,
    this.footer,
    required this.searchHint,
    required this.onSearchChanged,
    this.onSearchSubmitted,
    required this.results,
  });

  final Widget? tabs;
  final Widget? trailing;
  final bool showSearch;
  final String title;
  final TextEditingController? searchController;
  final Widget? footer;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String>? onSearchSubmitted;
  final Widget results;

  @override
  Widget build(BuildContext context) {
    final progress = PickerExpansion.of(context)?.progress ?? 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height =
            constraints.maxHeight -
            (footer == null
                ? 0
                : AppDimensions.controlHeight + AppDimensions.space24);
        final scale = MediaQuery.textScalerOf(context).scale(20) / 20;
        final showHeader = !showSearch || height >= 184 * scale;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader)
              PickerSheetHeader(title: title, trailing: trailing)
            else if (progress < 1)
              const PickerGrabHandle(),
            if (tabs != null)
              Visibility(
                key: const ValueKey('picker-tabs'),
                visible: height >= 240 * scale,
                maintainState: true,
                child: tabs!,
              ),
            if (showSearch)
              Padding(
                key: const ValueKey('picker-search'),
                padding: AppDimensions.formHorizontalPadding.copyWith(
                  top: tabs == null ? 0 : AppDimensions.space8,
                  bottom: AppDimensions.space4,
                ),
                child: Row(
                  spacing: AppDimensions.space8,
                  children: [
                    if (!showHeader && progress > 0) const CloseButton(),
                    Expanded(
                      key: const ValueKey('picker-query'),
                      child: AppField.search(
                        controller: searchController,
                        hint: searchHint,
                        onChanged: onSearchChanged,
                        onSubmitted: onSearchSubmitted,
                      ),
                    ),
                    if (!showHeader && trailing != null) trailing!,
                  ],
                ),
              ),
            Flexible(child: results),
            ?footer,
          ].staggered(dy: 0),
        );
      },
    );
  }
}

class PickerEmptyState extends StatelessWidget {
  const PickerEmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppDimensions.space24),
    child: Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

class CategoryPickerTabs extends StatelessWidget {
  const CategoryPickerTabs({
    super.key,
    required this.allLabel,
    required this.groups,
    required this.onSelected,
  });

  final String allLabel;
  final List<({String label, IconData icon})> groups;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const inset = AppDimensions.segmentedControlInset;
    const halfGap = EdgeInsets.symmetric(horizontal: inset / 2);
    Widget tab(String label, IconData icon) => Tab(
      height: AppDimensions.touchTarget,
      icon: Pressable.feedback(
        child: Tooltip(
          message: label,
          child: SizedBox.square(
            dimension: AppDimensions.touchTarget,
            child: Center(child: Icon(icon, size: AppDimensions.iconSize)),
          ),
        ),
      ),
    );

    return Padding(
      padding: AppDimensions.formHorizontalPadding,
      child: RaisedSurface(
        shape: StadiumBorder(
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        child: Padding(
          padding: halfGap,
          child: DefaultTabController(
            length: groups.length + 1,
            animationDuration: AppMotion.transitionFor(context),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelPadding: halfGap,
              dividerHeight: 0,
              labelColor: context.colors.onPrimaryContainer,
              unselectedLabelColor: context.colors.onSurfaceVariant,
              splashBorderRadius: AppDimensions.controlRadius,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorWeight: 0,
              indicatorPadding: const EdgeInsets.symmetric(
                horizontal: inset / 2,
                vertical: inset,
              ),
              indicator: ShapeDecoration(
                color: context.colors.primaryContainer,
                shape: const StadiumBorder(),
              ),
              onTap: onSelected,
              tabs: [
                tab(allLabel, PhosphorIconsRegular.squaresFour),
                for (final group in groups) tab(group.label, group.icon),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
