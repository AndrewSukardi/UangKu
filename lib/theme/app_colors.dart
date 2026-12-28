import 'package:flutter/material.dart';

abstract final class AppColors {
  static const brandPrimary = Color(0xFF59C7D8);
  static const onPrimary = Color(0xFF10343B);
  static const lightBackground = Color(0xFFF5F8FA);
  static const darkBackground = Color(0xFF10181E);
  static const _lightSurface = Colors.white;
  static const _darkSurface = Color(0xFF19252D);
  static const _lightSurfaceSecondary = Color(0xFFEDF2F5);
  static const _darkSurfaceSecondary = Color(0xFF22313A);
  static const _lightOnSurface = Color(0xFF152D36);
  static const _darkOnSurface = Color(0xFFEAF4F6);

  static final light = ColorScheme.light(
    primary: brandPrimary,
    onPrimary: onPrimary,
    primaryContainer: ExtraColors.light.aqua.container,
    onPrimaryContainer: ExtraColors.light.aqua.foreground,
    secondary: ExtraColors.light.primaryAction,
    onSecondary: Colors.white,
    secondaryContainer: _lightSurfaceSecondary,
    onSecondaryContainer: _lightOnSurface,
    tertiary: ExtraColors.light.lavender.foreground,
    onTertiary: Colors.white,
    tertiaryContainer: ExtraColors.light.lavender.container,
    onTertiaryContainer: ExtraColors.light.lavender.foreground,
    surface: _lightSurface,
    onSurface: _lightOnSurface,
    onSurfaceVariant: const Color(0xFF526873),
    outline: const Color(0xFF71858F),
    outlineVariant: const Color(0xFFDCE5E9),
    surfaceContainerLowest: _lightSurface,
    surfaceContainerLow: lightBackground,
    surfaceContainer: _lightSurfaceSecondary,
    surfaceContainerHigh: _lightSurfaceSecondary,
    surfaceContainerHighest: _lightSurfaceSecondary,
    error: ExtraColors.light.error.foreground,
    onError: Colors.white,
    errorContainer: ExtraColors.light.error.container,
    onErrorContainer: ExtraColors.light.error.onContainer,
    scrim: const Color(0x66000000),
    inverseSurface: _darkSurface,
    onInverseSurface: _darkOnSurface,
    inversePrimary: ExtraColors.dark.primaryAction,
  );

  static final dark = ColorScheme.dark(
    primary: brandPrimary,
    onPrimary: onPrimary,
    primaryContainer: ExtraColors.dark.aqua.container,
    onPrimaryContainer: ExtraColors.dark.aqua.foreground,
    secondary: ExtraColors.dark.primaryAction,
    onSecondary: onPrimary,
    secondaryContainer: _darkSurfaceSecondary,
    onSecondaryContainer: _darkOnSurface,
    tertiary: ExtraColors.dark.lavender.foreground,
    onTertiary: ExtraColors.dark.lavender.container,
    tertiaryContainer: ExtraColors.dark.lavender.container,
    onTertiaryContainer: ExtraColors.dark.lavender.foreground,
    surface: _darkSurface,
    onSurface: _darkOnSurface,
    onSurfaceVariant: const Color(0xFFA1B6C0),
    outline: const Color(0xFF708894),
    outlineVariant: const Color(0xFF30424C),
    surfaceContainerLowest: darkBackground,
    surfaceContainerLow: _darkSurface,
    surfaceContainer: _darkSurfaceSecondary,
    surfaceContainerHigh: _darkSurfaceSecondary,
    surfaceContainerHighest: _darkSurfaceSecondary,
    error: ExtraColors.dark.error.foreground,
    onError: ExtraColors.dark.error.container,
    errorContainer: ExtraColors.dark.error.container,
    onErrorContainer: ExtraColors.dark.error.onContainer,
    scrim: const Color(0x99000000),
    inverseSurface: lightBackground,
    onInverseSurface: _lightOnSurface,
    inversePrimary: ExtraColors.light.primaryAction,
  );
}

@immutable
class AppColorPair {
  const AppColorPair(this.container, this.foreground, {Color? onContainer})
    : onContainer = onContainer ?? foreground;

  final Color container;
  final Color foreground;
  final Color onContainer;

  AppColorPair lerp(AppColorPair other, double t) => AppColorPair(
    Color.lerp(container, other.container, t)!,
    Color.lerp(foreground, other.foreground, t)!,
    onContainer: Color.lerp(onContainer, other.onContainer, t),
  );
}

@immutable
class ExtraColors extends ThemeExtension<ExtraColors> {
  const ExtraColors({
    required this.primaryAction,
    required this.disabledContainer,
    required this.disabledForeground,
    required this.aqua,
    required this.mint,
    required this.lavender,
    required this.peach,
    required this.blue,
    required this.rose,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final Color primaryAction;
  final Color disabledContainer;
  final Color disabledForeground;
  final AppColorPair aqua;
  final AppColorPair mint;
  final AppColorPair lavender;
  final AppColorPair peach;
  final AppColorPair blue;
  final AppColorPair rose;
  final AppColorPair success;
  final AppColorPair warning;
  final AppColorPair error;
  final AppColorPair info;

  static const light = ExtraColors(
    primaryAction: Color(0xFF196C7C),
    disabledContainer: Color(0xFFE2E8EC),
    disabledForeground: Color(0xFF8798A1),
    aqua: AppColorPair(Color(0xFFD5F1F5), Color(0xFF175663)),
    mint: AppColorPair(Color(0xFFDDF3E6), Color(0xFF246345)),
    lavender: AppColorPair(Color(0xFFEDE6FA), Color(0xFF65449A)),
    peach: AppColorPair(Color(0xFFFCE9D8), Color(0xFF965523)),
    blue: AppColorPair(Color(0xFFE1ECFC), Color(0xFF315D9B)),
    rose: AppColorPair(Color(0xFFF9E3ED), Color(0xFF98456D)),
    success: AppColorPair(
      Color(0xFFDDF3E6),
      Color(0xFF15803D),
      onContainer: Color(0xFF166534),
    ),
    warning: AppColorPair(
      Color(0xFFFFF0D8),
      Color(0xFFB45309),
      onContainer: Color(0xFF92400E),
    ),
    error: AppColorPair(
      Color(0xFFFEE2E2),
      Color(0xFFDC2626),
      onContainer: Color(0xFFB91C1C),
    ),
    info: AppColorPair(
      Color(0xFFE1ECFC),
      Color(0xFF2563EB),
      onContainer: Color(0xFF1D4ED8),
    ),
  );

  static const dark = ExtraColors(
    primaryAction: Color(0xFF83D6E3),
    disabledContainer: Color(0xFF293740),
    disabledForeground: Color(0xFF73848E),
    aqua: AppColorPair(Color(0xFF143F49), Color(0xFF83D6E3)),
    mint: AppColorPair(Color(0xFF183A30), Color(0xFF9DE3B9)),
    lavender: AppColorPair(Color(0xFF302640), Color(0xFFC9B4F4)),
    peach: AppColorPair(Color(0xFF422F22), Color(0xFFF5C59A)),
    blue: AppColorPair(Color(0xFF21334D), Color(0xFFABC9FA)),
    rose: AppColorPair(Color(0xFF402735), Color(0xFFF1B2D1)),
    success: AppColorPair(Color(0xFF183A30), Color(0xFF6EE7A0)),
    warning: AppColorPair(Color(0xFF422F22), Color(0xFFFCD34D)),
    error: AppColorPair(Color(0xFF46262B), Color(0xFFFCA5A5)),
    info: AppColorPair(Color(0xFF21334D), Color(0xFF93C5FD)),
  );

  @override
  ExtraColors copyWith({
    Color? primaryAction,
    Color? disabledContainer,
    Color? disabledForeground,
    AppColorPair? aqua,
    AppColorPair? mint,
    AppColorPair? lavender,
    AppColorPair? peach,
    AppColorPair? blue,
    AppColorPair? rose,
    AppColorPair? success,
    AppColorPair? warning,
    AppColorPair? error,
    AppColorPair? info,
  }) => ExtraColors(
    primaryAction: primaryAction ?? this.primaryAction,
    disabledContainer: disabledContainer ?? this.disabledContainer,
    disabledForeground: disabledForeground ?? this.disabledForeground,
    aqua: aqua ?? this.aqua,
    mint: mint ?? this.mint,
    lavender: lavender ?? this.lavender,
    peach: peach ?? this.peach,
    blue: blue ?? this.blue,
    rose: rose ?? this.rose,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    info: info ?? this.info,
  );

  @override
  ExtraColors lerp(ThemeExtension<ExtraColors>? other, double t) {
    if (other is! ExtraColors) return this;
    return ExtraColors(
      primaryAction: Color.lerp(primaryAction, other.primaryAction, t)!,
      disabledContainer: Color.lerp(
        disabledContainer,
        other.disabledContainer,
        t,
      )!,
      disabledForeground: Color.lerp(
        disabledForeground,
        other.disabledForeground,
        t,
      )!,
      aqua: aqua.lerp(other.aqua, t),
      mint: mint.lerp(other.mint, t),
      lavender: lavender.lerp(other.lavender, t),
      peach: peach.lerp(other.peach, t),
      blue: blue.lerp(other.blue, t),
      rose: rose.lerp(other.rose, t),
      success: success.lerp(other.success, t),
      warning: warning.lerp(other.warning, t),
      error: error.lerp(other.error, t),
      info: info.lerp(other.info, t),
    );
  }
}
