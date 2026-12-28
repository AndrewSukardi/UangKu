import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/app_dimensions.dart';

class WalletDeck extends StatefulWidget {
  const WalletDeck({
    super.key,
    required this.walletIds,
    required this.selectedIndex,
    required this.onSelect,
    required this.previewBuilder,
    required this.activeCard,
  });

  final List<int> walletIds;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget Function(int index) previewBuilder;
  final Widget activeCard;

  static EdgeInsets paddingFor(int count) => EdgeInsets.fromLTRB(
    AppDimensions.space16,
    count > 1 ? math.min(count, 3) * AppDimensions.space16 : 0,
    AppDimensions.space16,
    AppDimensions.space24,
  );

  @override
  State<WalletDeck> createState() => _WalletDeckState();
}

class _WalletDeckState extends State<WalletDeck>
    with SingleTickerProviderStateMixin {
  // Zero is the resting stack. Either end is one wallet away.
  late final AnimationController _turn;
  Axis _axis = Axis.horizontal;
  double _distance = 0;
  bool _tracking = false;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(
      vsync: this,
      lowerBound: -1,
      upperBound: 1,
      value: 0,
    );
  }

  int _neighbor(int index, int step) =>
      (index + step) % widget.walletIds.length;

  Map<int, int> _depths(int index) => {
    if (widget.walletIds.length > 2) _neighbor(index, 2): 2,
    if (widget.walletIds.length > 1) _neighbor(index, 1): 1,
    index: 0,
  };

  @override
  void didUpdateWidget(WalletDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        !listEquals(oldWidget.walletIds, widget.walletIds)) {
      _tracking = false;
      _turn.value = 0;
    }
  }

  void _start(Axis axis) {
    if (_turn.isAnimating) return;
    _tracking = true;
    _axis = axis;
    _distance = 0;
  }

  void _update(DragUpdateDetails details) {
    if (!_tracking) return;
    _distance += details.primaryDelta!;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _turn.value = (_distance / 224).clamp(-0.85, 0.85);
    }
  }

  void _end(DragEndDetails details) {
    if (!_tracking) return;
    _tracking = false;
    final speed = details.primaryVelocity ?? 0;
    final fling = speed.abs() >= 450;
    final step = fling || _distance.abs() >= AppDimensions.touchTarget
        ? (fling ? speed : _distance).sign.toInt()
        : 0;
    _settle(step);
  }

  void _cancel(Axis axis) {
    if (!_tracking || axis != _axis) return;
    _tracking = false;
    _settle(0);
  }

  Future<void> _settle(int step) async {
    if (_turn.isAnimating) return;
    final duration = AppMotion.fastFor(context);
    if (duration != Duration.zero && _turn.value != step) {
      try {
        await _turn
            .animateTo(
              step.toDouble(),
              duration: duration,
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    if (step != 0) widget.onSelect(_neighbor(widget.selectedIndex, step));
    _turn.value = 0;
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.walletIds.length;
    final padding = WalletDeck.paddingFor(count);
    if (count == 1) {
      return Padding(
        padding: padding,
        child: IntrinsicHeight(child: widget.activeCard),
      );
    }
    final current = widget.selectedIndex;
    final resting = _depths(current);
    final cards = {current: widget.activeCard};
    const peek = AppDimensions.space16;
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: context.tr('Previous wallet')): () =>
            _settle(-1),
        CustomSemanticsAction(label: context.tr('Next wallet')): () =>
            _settle(1),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (_) => _start(Axis.horizontal),
        onVerticalDragStart: (_) => _start(Axis.vertical),
        onHorizontalDragUpdate: _update,
        onVerticalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        onVerticalDragEnd: _end,
        onHorizontalDragCancel: () => _cancel(Axis.horizontal),
        onVerticalDragCancel: () => _cancel(Axis.vertical),
        child: Padding(
          // Leave room for the exposed headings and the arc of a turning card.
          padding: padding,
          // Measure the deck before transforms so previews and the active card
          // share their layout height throughout the swipe.
          child: IntrinsicHeight(
            child: AnimatedBuilder(
              animation: _turn,
              builder: (context, _) {
                final t = _turn.value.abs();
                final step = _turn.value.sign.toInt();
                final target = _neighbor(current, step);
                final ending = _depths(target);
                final indices = {...resting.keys, ...ending.keys}.toList();
                double depth(int i) {
                  final from = resting[i] ?? 2;
                  final to = ending[i] ?? 2;
                  return from + (to - from) * t;
                }

                double tuck(int i) {
                  if (!resting.containsKey(i)) return 1 - t;
                  if (!ending.containsKey(i)) return t;
                  return 0;
                }

                // Draw the deep cards first. The moving card trades places with
                // its neighbor halfway through the turn.
                final moving = step < 0 ? target : current;
                indices.sort((a, b) {
                  if (a == b) return 0;
                  if (a == moving || b == moving) {
                    final inFront = step < 0 ? t >= 0.5 : t < 0.5;
                    return (a == moving ? 1 : -1) * (inFront ? 1 : -1);
                  }
                  return (depth(b) + tuck(b)).compareTo(depth(a) + tuck(a));
                });
                return Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  fit: StackFit.passthrough,
                  children: [
                    for (final i in indices)
                      Builder(
                        key: ValueKey(widget.walletIds[i]),
                        builder: (_) {
                          final d = depth(i);
                          // Keep incoming and outgoing cards behind the stack as
                          // they slide into or out of the exposed edge.
                          final tucked = tuck(i);
                          final arc = i == moving ? math.sin(math.pi * t) : 0.0;
                          final dx = _axis == Axis.horizontal
                              ? step * AppDimensions.space16 * arc
                              : 0.0;
                          final dy = _axis == Axis.vertical
                              ? step * AppDimensions.space16 * arc
                              : AppDimensions.space8 * arc;
                          return Transform.translate(
                            offset: Offset(dx, dy - peek * (d - tucked)),
                            child: Transform.rotate(
                              angle: step * arc * 0.018,
                              child: Transform.scale(
                                scale:
                                    1 - 0.045 * d - 0.05 * tucked - 0.025 * arc,
                                alignment: Alignment.topCenter,
                                child: IgnorePointer(
                                  ignoring: i != current,
                                  child: ExcludeFocus(
                                    excluding: i != current,
                                    child: ExcludeSemantics(
                                      excluding: i != current,
                                      child: cards.putIfAbsent(
                                        i,
                                        () => widget.previewBuilder(i),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
