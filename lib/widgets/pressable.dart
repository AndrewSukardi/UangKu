import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool haptic;
  final bool? _feedbackEnabled;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.96,
    this.haptic = false,
  }) : _feedbackEnabled = null;

  /// Adds press motion to a child that already handles its own activation.
  const Pressable.feedback({
    super.key,
    required this.child,
    bool enabled = true,
    this.pressedScale = 0.96,
  }) : _feedbackEnabled = enabled,
       onTap = null,
       onLongPress = null,
       haptic = false;

  static WidgetStateProperty<Color?> focusOverlay(Color focusColor) =>
      WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) &&
                !states.contains(WidgetState.pressed)
            ? focusColor
            : Colors.transparent,
      );

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  // damping ratio ~0.57: one soft overshoot, like iOS
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 520,
    damping: 26,
  );
  static const _minPress = Duration(milliseconds: 70);
  static const _slop = 18.0;

  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  Timer? _timer;
  bool _down = false;
  DateTime _downAt = DateTime.now();
  Offset _downPos = Offset.zero;

  bool get _enabled =>
      widget._feedbackEnabled ??
      (widget.onTap != null || widget.onLongPress != null);

  void _press(Offset pos) {
    if (_down || !_enabled) return;
    _down = true;
    _downAt = DateTime.now();
    _downPos = pos;
    _timer?.cancel();
    _c.animateTo(
      widget.pressedScale,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
    );
  }

  void _release() {
    if (!_down) return;
    _down = false;
    final wait = _minPress - DateTime.now().difference(_downAt);
    if (wait > Duration.zero) {
      _timer = Timer(wait, _springBack);
    } else {
      _springBack();
    }
  }

  void _springBack() {
    if (!mounted) return;
    _c.animateWith(SpringSimulation(_spring, _c.value, 1, _c.velocity));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate = _enabled && !MediaQuery.disableAnimationsOf(context);

    void tap() {
      if (widget.haptic) HapticFeedback.selectionClick();
      widget.onTap?.call();
    }

    final content = AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => Transform.scale(
        scale: animate ? _c.value : 1,
        transformHitTests: false,
        child: child,
      ),
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: animate ? (e) => _press(e.position) : null,
      onPointerMove: (e) {
        if (_down && (e.position - _downPos).distance > _slop) _release();
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: widget._feedbackEnabled != null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap == null ? null : tap,
              onLongPress: widget.onLongPress,
              child: content,
            ),
    );
  }
}
