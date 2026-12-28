import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';

class PhosphorToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final double size;

  const PhosphorToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = AppDimensions.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final onColor = context.extra.primaryAction;
    final offColor = context.colors.onSurfaceVariant;
    final box = size.clamp(AppDimensions.touchTarget, double.infinity);

    return Semantics(
      toggled: value,
      button: true,
      child: Pressable(
        pressedScale: 0.9,
        haptic: true,
        onTap: () => onChanged(!value),
        child: SizedBox.square(
          dimension: box,
          child: Center(
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: value ? onColor : offColor),
              duration: const Duration(milliseconds: 220),
              builder: (context, color, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.85,
                      end: 1,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Icon(
                  value
                      ? PhosphorIconsFill.toggleRight
                      : PhosphorIcons.toggleLeft,
                  key: ValueKey(value),
                  size: size,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
