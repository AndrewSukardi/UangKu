import 'package:flutter/widgets.dart';

abstract final class AppDimensions {
  static const space4 = 4.0;
  static const space8 = 8.0;
  static const space16 = space8 * 2;
  static const space24 = space8 * 3;
  static const space32 = space8 * 4;

  // Flutter caps each corner at half the shorter side for compact controls.
  static const _corner = Radius.circular(controlHeight / 2);
  static const controlRadius = BorderRadius.all(_corner);
  static const cardRadius = controlRadius;
  static const iconButtonRadius = BorderRadius.all(
    Radius.circular(touchTarget / 2),
  );
  static const sheetRadius = BorderRadius.vertical(top: _corner);
  static const formHorizontalPadding = EdgeInsets.symmetric(
    horizontal: space16,
  );
  static const dialogHorizontalPadding = EdgeInsets.symmetric(
    horizontal: space24,
  );
  static const dialogFooterPadding = EdgeInsetsDirectional.only(
    start: space24,
    end: space24,
    bottom: space16,
  );
  static const segmentedControlInset = space4;
  static const bottomNavigationClearance = space8 * 14;
  static const iconSize = 20.0;
  static const controlHeight = 56.0;
  static const touchTarget = 48.0;
}
