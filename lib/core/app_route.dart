import 'package:flutter/material.dart';
import 'package:UangKu/theme/glass.dart';

import 'app_motion.dart';

abstract final class AppRoute {
  static Curve _curve(Animation<double> a) =>
      a.status == AnimationStatus.reverse
      ? Curves.easeInCubic
      : Curves.easeOutCubic;

  /// Modal form: slides up from the bottom.
  static Route<T> slideUp<T>(Widget page) => PageRouteBuilder<T>(
    fullscreenDialog: true,
    transitionDuration: AppMotion.transition,
    reverseTransitionDuration: AppMotion.fast,
    pageBuilder: (_, _, _) => PageBackdrop(child: page),
    transitionsBuilder: (context, anim, _, child) =>
        MediaQuery.disableAnimationsOf(context)
        ? child
        : SlideTransition(
            position: anim.drive(
              Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).chain(CurveTween(curve: _curve(anim))),
            ),
            child: RepaintBoundary(child: child),
          ),
  );
}
