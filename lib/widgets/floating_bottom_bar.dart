import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/segmented_tab_track.dart';

typedef BottomBarDestination = ({
  String label,
  IconData icon,
  IconData selectedIcon,
});

class MainNavigationBar extends StatelessWidget {
  const MainNavigationBar({
    super.key,
    required this.layout,
    required this.selectedIndex,
    required this.onSelected,
    required this.onAdd,
    this.collapse = kAlwaysDismissedAnimation,
  });

  final NavigationLayout layout;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onAdd;
  final Animation<double> collapse;

  @override
  Widget build(BuildContext context) {
    final separate = layout == NavigationLayout.separate;
    final glass = context.theme.extension<GlassStyle>();
    final plus = Icon(
      PhosphorIconsBold.plus,
      size: separate ? AppDimensions.iconSize : AppDimensions.space16,
      color: context.colors.onPrimary,
    );
    return FloatingBottomBar(
      collapse: collapse,
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      separateAction: separate,
      destinations: [
        (
          label: context.tr('Overview'),
          icon: PhosphorIconsRegular.house,
          selectedIcon: PhosphorIconsFill.house,
        ),
        (
          label: context.tr('Wallet'),
          icon: PhosphorIconsRegular.creditCard,
          selectedIcon: PhosphorIconsBold.creditCard,
        ),
        (
          label: context.tr('Analytics'),
          icon: PhosphorIconsRegular.chartPieSlice,
          selectedIcon: PhosphorIconsFill.chartPieSlice,
        ),
        (
          label: context.tr('More'),
          icon: PhosphorIconsRegular.circlesFour,
          selectedIcon: PhosphorIconsFill.circlesFour,
        ),
      ],
      action: Semantics(
        label: context.tr('Add transaction'),
        button: true,
        onTap: onAdd,
        excludeSemantics: true,
        child: Pressable(
          pressedScale: 0.9,
          onTap: onAdd,
          // Consume a hold so releasing it doesn't accidentally open a form.
          onLongPress: () {},
          child: separate && glass == null
              ? RaisedSurface(
                  color: context.colors.primary,
                  shape: const CircleBorder(),
                  child: Center(child: plus),
                )
              : Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: separate ? 0 : FloatingBottomBar.verticalInset,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: glass == null ? context.colors.primary : null,
                      gradient: glass == null
                          ? null
                          : LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color.lerp(
                                  context.colors.primary,
                                  Colors.white,
                                  0.55,
                                )!,
                                context.colors.primary,
                                const Color(0xFF39AFC8),
                              ],
                            ),
                      border: glass == null
                          ? null
                          : Border.all(color: glass.rim),
                      boxShadow: glass?.shadows,
                      shape: BoxShape.circle,
                    ),
                    child: Center(child: plus),
                  ),
                ),
        ),
      ),
    );
  }
}

class FloatingBottomBar extends StatelessWidget {
  const FloatingBottomBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
    required this.action,
    this.separateAction = false,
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
  final bool separateAction;
  final Animation<double> collapse;

  @override
  Widget build(BuildContext context) {
    final middle = destinations.length ~/ 2;
    final track = SegmentedTabTrack(
      // The center action has no navigation branch.
      selectedIndex: separateAction || selectedIndex < middle
          ? selectedIndex
          : selectedIndex + 1,
      indicatorShape: const StadiumBorder(),
      verticalInset: verticalInset,
      children: [
        for (final (index, destination) in destinations.indexed) ...[
          if (!separateAction && index == middle) action,
          _destination(context, index, destination),
        ],
      ],
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        horizontalInset,
        0,
        horizontalInset,
        bottomInset,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: AnimatedBuilder(
            animation: collapse,
            builder: _buildSurface,
            child: track,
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
    final opacity = 1 - const Interval(0, 0.4).transform(progress);
    return IgnorePointer(
      ignoring: !collapse.isDismissed,
      child: ExcludeSemantics(
        excluding: !collapse.isDismissed,
        child: Opacity(
          opacity: 1 - const Interval(0.7, 1).transform(progress),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              // Reserve a 48 dp hit area for each tab, including on 280 dp phones.
              const inset = AppDimensions.segmentedControlInset;
              final minTrackWidth =
                  (diameter + inset) * destinations.length + inset;
              final compact =
                  width < minTrackWidth + AppDimensions.space8 + height;
              final buttonSize = compact ? diameter : height;
              final gap = compact ? AppDimensions.space4 : AppDimensions.space8;
              final barWidth = separateAction
                  ? width - buttonSize - gap
                  : width;
              return SizedBox(
                width: width,
                height: height + (diameter - height) * shrink,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Both layouts converge on the centered wallet search button.
                    Positioned(
                      left: (width - diameter) * shrink / 2,
                      width: barWidth + (diameter - barWidth) * shrink,
                      top: 0,
                      bottom: 0,
                      child: RaisedSurface(
                        floating: true,
                        shape: StadiumBorder(
                          side: BorderSide(
                            color: context.colors.outlineVariant,
                          ),
                        ),
                        child: OverflowBox(
                          minWidth: barWidth,
                          maxWidth: barWidth,
                          child: Opacity(opacity: opacity, child: track),
                        ),
                      ),
                    ),
                    if (separateAction)
                      Positioned(
                        right: 0,
                        width: buttonSize,
                        height: buttonSize,
                        child: Opacity(opacity: opacity, child: action),
                      ),
                  ],
                ),
              );
            },
          ),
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
    final color = context.theme.extension<GlassStyle>() != null
        ? context.colors.onSurface
        : selected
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
