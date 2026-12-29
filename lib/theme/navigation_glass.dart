import 'package:flutter/material.dart';
import 'package:UangKu/core/app_motion.dart';

import 'glass.dart';

/// A thin, refracting surface for the rounded dock.
class NavigationGlass extends StatefulWidget {
  const NavigationGlass({
    super.key,
    required this.style,
    required this.shape,
    required this.child,
  });

  final GlassStyle style;
  final OutlinedBorder shape;
  final Widget child;

  @override
  State<NavigationGlass> createState() => _NavigationGlassState();
}

class _NavigationGlassState extends State<NavigationGlass> {
  Alignment? _touch;

  void _highlight(PointerEvent event) {
    final size = context.size!;
    if (size.isEmpty) return;
    final point = event.localPosition;
    setState(
      () => _touch = Alignment(
        2 * point.dx / size.width - 1,
        2 * point.dy / size.height - 1,
      ),
    );
  }

  void _release(PointerEvent event) => setState(() => _touch = null);

  @override
  Widget build(BuildContext context) {
    const tint = Color(0xFF0E223D);
    return Listener(
      onPointerDown: _highlight,
      onPointerMove: _highlight,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: GlassPanel(
        style: widget.style,
        shape: widget.shape,
        lens: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.10, 0.55, 0.92, 1],
          colors: [
            Color.lerp(tint, Colors.white, 0.45)!.withAlpha(152),
            tint.withAlpha(135),
            tint.withAlpha(116),
            tint.withAlpha(144),
            Color.lerp(tint, Colors.white, 0.32)!.withAlpha(145),
          ],
        ),
        child: AnimatedContainer(
          duration: _touch == null
              ? AppMotion.transitionFor(context)
              : Duration.zero,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: _touch ?? Alignment.center,
              radius: 1.4,
              colors: [
                Colors.white.withAlpha(_touch == null ? 0 : 46),
                Colors.white.withAlpha(0),
              ],
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
