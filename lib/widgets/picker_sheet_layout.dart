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
    this.loopOnOverflow = false,
  });

  final String allLabel;
  final List<({String label, IconData icon})> groups;
  final ValueChanged<int> onSelected;
  final bool loopOnOverflow;

  static const _inset = AppDimensions.segmentedControlInset;
  static const _halfGap = EdgeInsets.symmetric(horizontal: _inset / 2);
  static const _indicatorPadding = EdgeInsets.symmetric(
    horizontal: _inset / 2,
    vertical: _inset,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppDimensions.formHorizontalPadding,
      child: RaisedSurface(
        shape: StadiumBorder(
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        child: Padding(
          padding: _halfGap,
          child: DefaultTabController(
            length: groups.length + 1,
            animationDuration: AppMotion.transitionFor(context),
            child: LayoutBuilder(builder: _buildTrack),
          ),
        ),
      ),
    );
  }

  Widget _buildTrack(BuildContext context, BoxConstraints constraints) {
    const minWidth = AppDimensions.touchTarget + _inset;
    final entries = [
      (label: allLabel, icon: PhosphorIconsRegular.squaresFour),
      ...groups,
    ];
    if (loopOnOverflow) {
      final controller = DefaultTabController.of(context);
      final width = constraints.maxWidth;
      // Keep the trailing icon centered on the edge, even after a swipe.
      final fullTabs = (width / minWidth - 0.5).floor().clamp(
        1,
        entries.length,
      );
      final extent = width / (fullTabs + 0.5);

      Widget tab(int index, {ScrollPosition? scroll}) => _CategoryLoopTab(
        label: entries[index].label,
        icon: entries[index].icon,
        selected: index == controller.index,
        onPressed: () {
          if (scroll != null) {
            final first = (scroll.pixels / extent).round();
            if ((index - first) % entries.length == fullTabs) {
              final target = (first + 1) * extent;
              final duration = AppMotion.transitionFor(context);
              if (duration == Duration.zero) {
                scroll.jumpTo(target);
              } else {
                scroll.animateTo(
                  target,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                );
              }
            }
          }
          controller.index = index;
          onSelected(index);
        },
      );

      return SizedBox(
        height: AppDimensions.touchTarget,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (entries.length * minWidth <= width) {
              return Row(
                children: [
                  for (var i = 0; i < entries.length; i++)
                    SizedBox(width: minWidth, child: tab(i)),
                ],
              );
            }
            return CarouselView.builder(
              infinite: true,
              itemSnapping: true,
              itemCount: entries.length,
              itemExtent: extent,
              shrinkExtent: extent,
              itemBuilder: (context, index) =>
                  tab(index, scroll: Scrollable.of(context).position),
            );
          },
        ),
      );
    }

    return TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelPadding: _halfGap,
      dividerHeight: 0,
      labelColor: context.colors.onPrimaryContainer,
      unselectedLabelColor: context.colors.onSurfaceVariant,
      splashBorderRadius: AppDimensions.controlRadius,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorWeight: 0,
      indicatorPadding: _indicatorPadding,
      indicator: ShapeDecoration(
        color: context.colors.primaryContainer,
        shape: const StadiumBorder(),
      ),
      onTap: onSelected,
      tabs: [
        for (final entry in entries)
          Tab(
            height: AppDimensions.touchTarget,
            icon: Pressable.feedback(
              child: Tooltip(
                message: entry.label,
                child: SizedBox.square(
                  dimension: AppDimensions.touchTarget,
                  child: Center(
                    child: Icon(entry.icon, size: AppDimensions.iconSize),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryLoopTab extends StatelessWidget {
  const _CategoryLoopTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: CategoryPickerTabs._indicatorPadding,
            child: AnimatedContainer(
              duration: AppMotion.transitionFor(context),
              curve: Curves.easeOutCubic,
              decoration: ShapeDecoration(
                color: selected ? colors.primaryContainer : Colors.transparent,
                shape: const StadiumBorder(),
              ),
            ),
          ),
          IconButton(
            onPressed: onPressed,
            tooltip: label,
            color: selected
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
            icon: Icon(icon, size: AppDimensions.iconSize),
          ),
        ],
      ),
    );
  }
}
