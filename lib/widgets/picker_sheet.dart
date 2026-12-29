import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';

/// One route and one copy of the form for both the sheet and the full page.
Future<T?> showPickerSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  double compactMaxFraction = .75,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: useRootNavigator,
  isScrollControlled: true,
  enableDrag: false,
  showDragHandle: false,
  backgroundColor: Colors.transparent,
  elevation: 0,
  shape: const RoundedRectangleBorder(),
  constraints: const BoxConstraints(maxWidth: double.infinity),
  sheetAnimationStyle: AppMotion.sheet(context),
  builder: (context) => _PickerSurface(
    compactMaxFraction: compactMaxFraction,
    child: Builder(builder: builder),
  ),
);

class PickerExpansion extends InheritedWidget {
  const PickerExpansion({
    super.key,
    required this.progress,
    required this.toggle,
    required super.child,
  });

  final double progress;
  final VoidCallback toggle;

  static PickerExpansion? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PickerExpansion>();

  @override
  bool updateShouldNotify(PickerExpansion oldWidget) =>
      progress != oldWidget.progress;
}

class _PickerSurface extends StatefulWidget {
  const _PickerSurface({required this.compactMaxFraction, required this.child});
  final double compactMaxFraction;
  final Widget child;

  @override
  State<_PickerSurface> createState() => _PickerSurfaceState();
}

class _PickerSurfaceState extends State<_PickerSurface>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    lowerBound: -1,
    value: 0,
  );
  static const _pullThreshold = AppDimensions.space8 * 10;
  static const _fling = 700.0;

  final _content = GlobalKey();
  bool _expanded = false;
  bool _dragging = false;
  double _compactHeight = 0;
  double _drag = 0;
  bool _pulling = false;
  double _start = 0;

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  double get _keyboard => MediaQuery.viewInsetsOf(context).bottom;

  void _begin() {
    _animation.stop();
    _start = _animation.value;
    _drag = 0;
    if (_start == 0) {
      _compactHeight = context.size!.height - _keyboard;
    } else if (_start == 1) {
      // The query, keyboard or selected tab may have changed in full screen.
      final view = View.of(context);
      final contentHeight =
          _content.currentContext!.size!.height -
          view.viewPadding.top / view.devicePixelRatio;
      final maxHeight =
          MediaQuery.sizeOf(context).height * widget.compactMaxFraction;
      final nextHeight = math.min(maxHeight, contentHeight);
      if ((nextHeight - _compactHeight).abs() > AppDimensions.space24) {
        _compactHeight = nextHeight;
      }
    }
  }

  void _track(double dy) {
    _drag += dy;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final available = MediaQuery.sizeOf(context).height - _keyboard;
    final range = math.max(_pullThreshold, available - _compactHeight);
    final value = _start - _drag / range;
    _animation.value = !_expanded && value < 0
        ? -_drag / math.max(_compactHeight, 1)
        : value.clamp(0.0, 1.0);
  }

  void _settle(bool expanded) {
    if (_expanded != expanded) setState(() => _expanded = expanded);
    final duration = AppMotion.emphasizedFor(context);
    final target = expanded ? 1.0 : 0.0;
    if (duration == Duration.zero) {
      _animation.value = target;
    } else {
      _animation.animateTo(
        target,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _release(double velocity) {
    final down = _drag >= _pullThreshold || (_drag > 0 && velocity > _fling);
    final up =
        _drag <= -AppDimensions.touchTarget ||
        (_drag < 0 && velocity < -_fling);
    if (_expanded) {
      _settle(!down);
    } else if (down) {
      Navigator.of(context).pop();
    } else {
      _settle(up);
    }
  }

  // A scrolling list owns the gesture until its top edge is reached.
  // Only direct pulls count. A ballistic scroll must never collapse a page.
  bool _onScroll(ScrollNotification event) {
    if (!_expanded || event.depth != 0 || event.metrics.axis != Axis.vertical) {
      return false;
    }
    if (event is OverscrollNotification &&
        event.dragDetails != null &&
        event.overscroll < 0) {
      if (!_pulling) _begin();
      _pulling = true;
      _track(-event.overscroll);
      return true;
    }
    if (_pulling) {
      if (event is ScrollUpdateNotification && event.metrics.extentBefore > 0) {
        _pulling = false;
        _settle(true);
      } else if (event is ScrollEndNotification) {
        _pulling = false;
        _release(event.dragDetails?.primaryVelocity ?? 0);
      }
    }
    return false;
  }

  void _toggle() {
    _begin();
    _settle(!_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: (_) {
        _dragging = true;
        _begin();
      },
      onVerticalDragUpdate: (details) => _track(details.primaryDelta!),
      onVerticalDragEnd: (details) {
        _dragging = false;
        _release(details.primaryVelocity ?? 0);
      },
      onVerticalDragCancel: () {
        if (_dragging) _settle(_expanded);
        _dragging = false;
      },
      child: Listener(
        onPointerSignal: (event) {
          if (!_expanded &&
              event is PointerScrollEvent &&
              event.scrollDelta.dy > 0) {
            _toggle();
          }
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ScrollConfiguration(
            behavior: behavior.copyWith(
              overscroll: false,
              physics: _expanded
                  ? const ClampingScrollPhysics()
                  : const _CompactPhysics(),
            ),
            child: _animatedSurface(context),
          ),
        ),
      ),
    );
  }

  Widget _animatedSurface(BuildContext context) {
    final colors = context.colors;
    final glass = context.theme.extension<GlassStyle>();
    // The route removes top MediaQuery padding. Paint behind the status bar
    // while keeping the full-page title and actions below it.
    final view = View.of(context);
    final top = view.viewPadding.top / view.devicePixelRatio;
    final keyboard = _keyboard;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(0.0, constraints.maxHeight - keyboard);
        final compactMax = math.min(
          available,
          constraints.maxHeight * widget.compactMaxFraction,
        );
        return AnimatedBuilder(
          animation: _animation,
          child: widget.child,
          builder: (context, child) {
            final t = _animation.value.clamp(0.0, 1.0);
            final compact = math.min(_compactHeight, compactMax);
            final height = compact + (available - compact) * t;
            final radius = BorderRadius.lerp(
              AppDimensions.sheetRadius,
              BorderRadius.zero,
              t,
            )!;
            final body = PickerExpansion(
              progress: t,
              toggle: _toggle,
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1,
                child: SafeArea(
                  key: _content,
                  top: false,
                  minimum: EdgeInsets.only(top: top * t),
                  child: child!,
                ),
              ),
            );
            return Transform.translate(
              offset: Offset(0, -math.min(0.0, _animation.value) * compact),
              child: Padding(
                padding: EdgeInsets.only(bottom: keyboard),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    minHeight: t == 0 ? 0 : height,
                    maxHeight: t == 0 ? compactMax : height,
                  ),
                  child: glass != null
                      ? GlassPanel(
                          style: glass,
                          shape: RoundedRectangleBorder(borderRadius: radius),
                          floating: true,
                          child: body,
                        )
                      : Material(
                          color: AppSurface.overlay(colors),
                          shape: RoundedRectangleBorder(
                            borderRadius: radius,
                            side: BorderSide.lerp(
                              AppSurface.edge(colors),
                              BorderSide.none,
                              t,
                            ),
                          ),
                          animationDuration: Duration.zero,
                          elevation: AppSurface.elevation(colors) * (1 - t),
                          shadowColor: AppSurface.shadowColor(colors),
                          clipBehavior: Clip.antiAlias,
                          child: body,
                        ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// In compact mode the first vertical swipe belongs to the sheet. Horizontal
/// tab strips, text selection and other controls keep their normal gestures.
class _CompactPhysics extends ScrollPhysics {
  const _CompactPhysics({super.parent});

  @override
  _CompactPhysics applyTo(ScrollPhysics? ancestor) =>
      _CompactPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.axis == Axis.horizontal &&
      super.shouldAcceptUserOffset(position);
}
