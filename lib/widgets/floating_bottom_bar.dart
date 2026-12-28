import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/segmented_tab_track.dart';

typedef BottomBarDestination = ({
  String label,
  IconData icon,
  IconData selectedIcon,
});

class FloatingBottomBar extends StatelessWidget {
  const FloatingBottomBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
    required this.action,
    this.collapse = kAlwaysDismissedAnimation,
  }) : assert(destinations.length == 4);

  static const horizontalInset = AppDimensions.space8;
  static const bottomInset = AppDimensions.space24;
  static const height = 50.0;
  static const maxWidth = 300.0;
  static const verticalInset = 6.0;

  final int selectedIndex;
  final List<BottomBarDestination> destinations;
  final ValueChanged<int> onSelected;
  final Widget action;
  final Animation<double> collapse;

  @override
  Widget build(BuildContext context) {
    final middle = destinations.length ~/ 2;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        horizontalInset,
        0,
        horizontalInset,
        bottomInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: AnimatedBuilder(
            animation: collapse,
            builder: _buildSurface,
            child: SegmentedTabTrack(
              // The center action has no navigation branch.
              selectedIndex: selectedIndex < middle
                  ? selectedIndex
                  : selectedIndex + 1,
              indicatorShape: const StadiumBorder(),
              verticalInset: verticalInset,
              children: [
                for (final (index, destination) in destinations.indexed) ...[
                  if (index == middle) action,
                  _destination(context, index, destination),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSurface(BuildContext context, Widget? track) {
    if (collapse.isCompleted) return const SizedBox.shrink();
    final progress = collapse.value;
    final shrink = const Interval(
      0,
      0.8,
      curve: Curves.easeInOutCubic,
    ).transform(progress);
    const diameter = AppDimensions.touchTarget;
    final icons = ExcludeSemantics(
      excluding: !collapse.isDismissed,
      child: Opacity(
        opacity: 1 - const Interval(0, 0.4).transform(progress),
        child: track,
      ),
    );
    return IgnorePointer(
      ignoring: !collapse.isDismissed,
      child: Opacity(
        opacity: 1 - const Interval(0.7, 1).transform(progress),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              width: width + (diameter - width) * shrink,
              height: height + (diameter - height) * shrink,
              child: RaisedSurface(
                shape: StadiumBorder(
                  side: BorderSide(color: context.colors.outlineVariant),
                ),
                // Clip the full-width track instead of squeezing its icons.
                child: OverflowBox(
                  minWidth: width,
                  maxWidth: width,
                  child: icons,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    int index,
    BottomBarDestination destination,
  ) {
    final selected = selectedIndex == index;
    final color = selected
        ? context.colors.onPrimaryContainer
        : context.colors.onSurfaceVariant;
    return Semantics(
      label: destination.label,
      button: true,
      selected: selected,
      child: Pressable(
        pressedScale: 0.88,
        onTap: () => onSelected(index),
        child: Center(
          child: Icon(
            selected ? destination.selectedIcon : destination.icon,
            size: AppDimensions.iconSize,
            color: color,
          ),
        ),
      ),
    );
  }
}
