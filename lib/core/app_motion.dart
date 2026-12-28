import 'package:flutter/material.dart';

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 140);
  static const transition = Duration(milliseconds: 180);
  static const emphasized = Duration(milliseconds: 330);
  static const reveal = Duration(milliseconds: 350);
  static const stagger = Duration(milliseconds: 70);
  static const revealOffset = 12.0;

  static Duration fastFor(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : fast;

  static Duration transitionFor(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : transition;

  static Duration emphasizedFor(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : emphasized;

  static AnimationStyle sheet(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: transition, reverseDuration: fast);
}
