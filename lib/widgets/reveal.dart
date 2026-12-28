import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/scheduler.dart';

import 'package:UangKu/core/app_motion.dart';

bool _reduceMotion(BuildContext c) => MediaQuery.disableAnimationsOf(c);

/// Coordinates only the items currently entering a route. Layout determines
/// their order, including across separate lists, nested sections and wraps.
class _RevealBatch {
  static final _routes = Expando<_RevealBatch>();

  static _RevealBatch of(BuildContext context) {
    final scope = ModalRoute.of(context) ?? View.of(context);
    return _routes[scope] ??= _RevealBatch();
  }

  final _items = <_RevealState>{};
  bool _scheduled = false;

  void add(_RevealState item) {
    _items.add(item);
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback(_order);
  }

  void _order(Duration now) {
    _scheduled = false;
    final positions = <({Rect bounds, _RevealState item})>[];
    for (final item in _items.toList()) {
      final bounds = item._bounds();
      if (bounds == null) {
        item._finish();
      } else {
        positions.add((bounds: bounds, item: item));
      }
    }
    positions.sort((a, b) => a.bounds.top.compareTo(b.bounds.top));
    final rows = <List<_RevealState>>[];
    Rect? band;
    for (final position in positions) {
      final bounds = position.bounds;
      // Center-aligned siblings can have different heights. A container and
      // its children may overlap too, so only merge side-by-side items.
      if (band == null ||
          bounds.top >= band.bottom ||
          (bounds.top - band.top > 1 && bounds.overlaps(band))) {
        rows.add([]);
        band = bounds;
      } else {
        band = band.expandToInclude(bounds);
      }
      rows.last.add(position.item);
    }

    // Keep long lists responsive by fitting all starts into one fade duration.
    final step =
        rows.length > 1 &&
            AppMotion.stagger * (rows.length - 1) > AppMotion.reveal
        ? AppMotion.reveal ~/ (rows.length - 1)
        : AppMotion.stagger;
    var next = now;
    for (final row in rows) {
      // Late data can insert rows above a waiting footer. Reorder pending
      // rows without restarting a fade that is already underway.
      final previous = row.map((item) => item._start).nonNulls.firstOrNull;
      final start = previous != null && previous <= now ? previous : next;
      for (final item in row) {
        item._start = start;
      }
      next = start + step;
      if (next < now) next = now;
    }
  }
}

Widget _revealItem(Widget child, double dy) => Reveal(
  key: child.key == null ? null : ValueKey<Key>(child.key!),
  dy: dy,
  child: child,
);

/// Lazy lists and grids participate without building offscreen children.
IndexedWidgetBuilder revealItems(
  IndexedWidgetBuilder builder, {
  double dy = AppMotion.revealOffset,
}) =>
    (context, index) => _revealItem(builder(context, index), dy);

extension RevealList on List<Widget> {
  List<Widget> staggered({double dy = AppMotion.revealOffset}) => [
    for (final child in this)
      if (child is SizedBox && child.child == null ||
          child is Divider ||
          child is Spacer ||
          child is Flexible)
        child
      else
        _revealItem(child, dy),
  ];
}

/// Fades and optionally lifts a mounted item without changing its layout.
/// Wrap a whole card, including its surface and contents, in a single reveal.
/// Stagger sibling cards and leave rows inside a shared surface unwrapped.
/// Rebuilding the same item keeps its animation, focus and child state.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.duration = AppMotion.reveal,
    this.dy = AppMotion.revealOffset,
  });

  final Widget child;
  final Duration duration;
  final double dy;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  final _value = ValueNotifier(1.0);
  late final _progress = Animation<double>.fromValueListenable(_value);
  Ticker? _ticker;
  _RevealBatch? _batch;
  Duration? _start;
  bool _active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    final entering = enabled && !_active;
    _active = enabled;
    if (!enabled ||
        _reduceMotion(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      _finish();
      return;
    }
    if (!entering || widget.duration == Duration.zero) return;
    if (widget.child case Collapse(visible: false)) return;
    _value.value = 0;
    _batch = _RevealBatch.of(context)..add(this);
    (_ticker ??= createTicker(_tick)).start();
  }

  Rect? _bounds() {
    final box = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final rect = Offset.zero & box.size;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport != null) {
      final local = MatrixUtils.transformRect(
        box.getTransformTo(viewport),
        rect,
      );
      if (!local.overlaps(viewport.paintBounds)) return null;
    }
    final bounds = MatrixUtils.transformRect(box.getTransformTo(null), rect);
    return bounds.isFinite && !bounds.isEmpty ? bounds : null;
  }

  void _tick(Duration _) {
    final start = _start;
    if (start == null) return;
    final elapsed = SchedulerBinding.instance.currentFrameTimeStamp - start;
    if (elapsed >= widget.duration) {
      _finish();
    } else if (elapsed > Duration.zero) {
      _value.value = Curves.easeOutCubic.transform(
        elapsed.inMicroseconds / widget.duration.inMicroseconds,
      );
    }
  }

  void _finish() {
    _ticker?.stop();
    _batch?._items.remove(this);
    _batch = null;
    _start = null;
    _value.value = 1;
  }

  @override
  void dispose() {
    _batch?._items.remove(this);
    _ticker?.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    alwaysIncludeSemantics: true,
    child: widget.dy == 0
        ? widget.child
        : AnimatedBuilder(
            animation: _progress,
            child: widget.child,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, widget.dy * (1 - _progress.value)),
              transformHitTests: false,
              child: child,
            ),
          ),
  );
}

/// Smoothly expands/collapses + fades a section when [visible] changes.
/// Keep it ALWAYS in the tree and toggle [visible] (don't use `if`).
/// [builder] is only called while visible; the last result is kept
/// during the exit animation.
class Collapse extends StatefulWidget {
  final bool visible;
  final WidgetBuilder builder;
  final EdgeInsets padding; // put the gap here so it animates too
  final Duration duration;
  final bool scrollIntoViewOnShow;
  final ScrollPositionAlignmentPolicy scrollAlignmentPolicy;

  const Collapse({
    super.key,
    required this.visible,
    required this.builder,
    this.padding = EdgeInsets.zero,
    this.duration = const Duration(milliseconds: 320),
    this.scrollIntoViewOnShow = false,
    this.scrollAlignmentPolicy = ScrollPositionAlignmentPolicy.explicit,
  });

  @override
  State<Collapse> createState() => _CollapseState();
}

class _CollapseState extends State<Collapse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible ? 1 : 0,
  );
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  Widget? _cached;

  @override
  void didUpdateWidget(Collapse old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) {
      if (widget.visible) {
        final animation = _c.forward();
        if (widget.scrollIntoViewOnShow) {
          if (_reduceMotion(context)) {
            _scrollIntoView(animate: false);
          } else {
            animation.then((_) => _scrollIntoView(animate: true));
          }
        }
      } else {
        _c.reverse();
      }
    }
  }

  void _scrollIntoView({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.visible) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: widget.scrollAlignmentPolicy,
        duration: animate ? AppMotion.transition : Duration.zero,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.visible) {
      _cached = Padding(
        padding: widget.padding,
        child: widget.builder(context),
      );
    }
    if (_reduceMotion(context)) {
      return widget.visible ? _cached! : const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) {
        if (_c.isDismissed) {
          _cached = null;
          return const SizedBox.shrink();
        }
        final content = FadeTransition(
          opacity: _a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, -.06),
              end: Offset.zero,
            ).animate(_a),
            child: _cached ?? const SizedBox.shrink(),
          ),
        );
        if (_c.isCompleted) return content; // no clipping when idle
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: _a.value.clamp(0.0, 1.0),
            child: content,
          ),
        );
      },
    );
  }
}
