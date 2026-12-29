import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/pressable.dart';

import 'app_colors.dart';
import 'app_dimensions.dart';
import 'app_surface.dart';
import 'app_typography.dart';
import 'glass.dart';

abstract final class AppTheme {
  static ButtonStyle choiceStyle(
    BuildContext context,
    ButtonStyle base, {
    required bool selected,
    BorderSide unselectedSide = BorderSide.none,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return base.copyWith(
      foregroundColor: selected
          ? WidgetStatePropertyAll(colors.onPrimaryContainer)
          : null,
      backgroundColor: selected
          ? WidgetStatePropertyAll(colors.primaryContainer)
          : null,
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(
            color: theme.extension<ExtraColors>()!.primaryAction,
            width: 2,
          );
        }
        return selected ? BorderSide(color: colors.primary) : unselectedSide;
      }),
    );
  }

  static ButtonStyle sectionButton(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final glass = theme.extension<GlassStyle>();
    return ElevatedButton.styleFrom(
      minimumSize: const Size(AppDimensions.touchTarget, 36),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space8 + AppDimensions.space4,
      ),
      foregroundColor: colors.onSurface,
      iconColor: colors.onSurface,
      backgroundColor: glass?.control ?? colors.surface,
      side: glass == null ? AppSurface.edge(colors) : BorderSide.none,
      textStyle: theme.textTheme.labelSmall,
    );
  }

  static const trailingTextButton = ButtonStyle(
    alignment: AlignmentDirectional.centerEnd,
    minimumSize: WidgetStatePropertyAll(Size.square(AppDimensions.touchTarget)),
    padding: WidgetStatePropertyAll(EdgeInsets.zero),
  );

  static const secondaryIconButton = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.square(AppDimensions.touchTarget)),
  );

  static ButtonStyle contextualAction(
    BuildContext context, {
    TextStyle? textStyle,
    bool trailing = false,
  }) {
    final accent = Theme.of(context).extension<ExtraColors>()!.primaryAction;
    final style = TextButton.styleFrom(
      foregroundColor: accent,
      textStyle: textStyle,
      backgroundColor: Colors.transparent,
      elevation: 0,
      side: BorderSide.none,
    );
    return trailing ? style.merge(trailingTextButton) : style;
  }

  static ButtonStyle destructiveConfirmation(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton.styleFrom(
      backgroundColor: colors.error,
      foregroundColor: colors.onError,
    );
  }

  static ButtonStyle dismissAction(BuildContext context) =>
      TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        backgroundColor: Colors.transparent,
        elevation: 0,
        side: BorderSide.none,
      ).merge(trailingTextButton);

  static ButtonStyle compactConfirmation(
    BuildContext context, {
    bool destructive = false,
  }) {
    final style = FilledButton.styleFrom(
      minimumSize: const Size(0, AppDimensions.touchTarget),
      padding: const EdgeInsets.all(AppDimensions.space8),
      textStyle: Theme.of(context).textTheme.labelMedium,
    );
    return destructive ? style.merge(destructiveConfirmation(context)) : style;
  }

  static final light = _build(
    AppColors.light,
    ExtraColors.light,
    AppColors.lightBackground,
  );

  static final dark = _build(
    AppColors.dark,
    ExtraColors.dark,
    AppColors.darkBackground,
  );

  static final glassDark = _build(
    AppColors.dark.copyWith(
      surface: const Color(0xFF1B2D43),
      onSurfaceVariant: const Color(0xFFDCEAF7),
      primaryContainer: const Color(0xBD12566B),
      onPrimaryContainer: const Color(0xFFD1FAFF),
      outlineVariant: const Color(0x42C6E6FF),
      outline: const Color(0x8FBBDAF0),
      secondaryContainer: const Color(0x70457092),
      surfaceContainerLowest: const Color(0x80122339),
      surfaceContainerLow: GlassStyle.dark.inset,
      surfaceContainer: const Color(0x66406280),
      surfaceContainerHigh: const Color(0x75547B99),
      surfaceContainerHighest: const Color(0x805C80A0),
    ),
    ExtraColors.dark.copyWith(
      disabledContainer: const Color(0x70344C66),
      disabledForeground: const Color(0xFF94AABD),
    ),
    Colors.transparent,
    glass: GlassStyle.dark,
  );

  static ThemeData _build(
    ColorScheme colors,
    ExtraColors extra,
    Color background, {
    GlassStyle? glass,
  }) {
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final text = base.textTheme
        .merge(AppTypography.scale)
        .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface);
    final elevation = glass == null ? AppSurface.elevation(colors) : 0.0;
    final shadow = glass?.shadow ?? AppSurface.shadowColor(colors);
    final edge = glass?.edge ?? AppSurface.edge(colors);
    final modalSurface = glass?.overlay ?? AppSurface.overlay(colors);
    const controlShape = StadiumBorder();
    final cardShape = RoundedRectangleBorder(
      borderRadius: AppDimensions.cardRadius,
      side: edge,
    );
    final pressFeedback = ButtonStyle(
      iconSize: const WidgetStatePropertyAll(AppDimensions.iconSize),
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.pressed) ? Colors.transparent : null,
      ),
      backgroundBuilder: (context, states, child) => Pressable.feedback(
        enabled: !states.contains(WidgetState.disabled),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    final button = pressFeedback.copyWith(
      minimumSize: const WidgetStatePropertyAll(
        Size(0, AppDimensions.controlHeight),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppDimensions.space24,
          vertical: AppDimensions.space16,
        ),
      ),
      shape: const WidgetStatePropertyAll(controlShape),
      textStyle: WidgetStatePropertyAll(text.labelLarge),
      elevation: const WidgetStatePropertyAll(0),
    );
    final raisedButton = button.copyWith(
      backgroundBuilder: glass?.buttonLayer(),
      elevation: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? 0 : elevation,
      ),
      shadowColor: WidgetStatePropertyAll(shadow),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    );
    final enabledBorder = OutlineInputBorder(
      borderRadius: AppDimensions.controlRadius,
      borderSide: BorderSide(color: colors.outline),
    );
    final errorBorder = enabledBorder.copyWith(
      borderSide: BorderSide(color: extra.error.onContainer),
    );

    Widget navigationIcon(IconData data) {
      final icon = Icon(data);
      return glass?.toolbarIcon(icon) ?? icon;
    }

    return base.copyWith(
      textTheme: text,
      iconTheme: base.iconTheme.copyWith(size: AppDimensions.iconSize),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            navigationIcon(PhosphorIconsBold.caretLeft),
        closeButtonIconBuilder: (_) => navigationIcon(PhosphorIconsBold.x),
        drawerButtonIconBuilder: (_) => const Icon(PhosphorIconsBold.list),
        endDrawerButtonIconBuilder: (_) => const Icon(PhosphorIconsBold.list),
      ),
      extensions: [extra, ?glass],
      scaffoldBackgroundColor: background,
      canvasColor: colors.surface,
      shadowColor: shadow,
      disabledColor: extra.disabledForeground,
      dividerColor: colors.outlineVariant,
      dividerTheme: DividerThemeData(color: colors.outlineVariant),
      focusColor: extra.primaryAction.withValues(alpha: 0.12),
      highlightColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        systemOverlayStyle: glass == null
            ? null
            : (colors.brightness == Brightness.light
                      ? SystemUiOverlayStyle.dark
                      : SystemUiOverlayStyle.light)
                  .copyWith(statusBarColor: Colors.transparent),
        foregroundColor: colors.onSurface,
        iconTheme: IconThemeData(
          color: colors.onSurface,
          size: AppDimensions.iconSize,
        ),
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        scrolledUnderElevation: elevation,
        titleSpacing: AppDimensions.formHorizontalPadding.left,
        titleTextStyle: text.titleMedium,
      ),
      cardTheme: CardThemeData(
        color: glass?.control ?? colors.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: elevation,
        shape: cardShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: modalSurface,
        modalBackgroundColor: modalSurface,
        modalBarrierColor: colors.scrim,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: elevation,
        modalElevation: elevation,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.sheetRadius,
          side: edge,
        ),
        dragHandleColor: colors.outline,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: modalSurface,
        barrierColor: colors.scrim,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: elevation,
        shape: cardShape,
        titleTextStyle: text.titleMedium,
        contentTextStyle: text.bodyLarge,
        actionsPadding: AppDimensions.dialogFooterPadding,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: modalSurface,
        rangePickerBackgroundColor: glass == null ? background : modalSurface,
        rangePickerHeaderBackgroundColor: modalSurface,
        rangePickerHeaderForegroundColor: colors.onSurface,
        shape: cardShape,
        confirmButtonStyle: TextButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          disabledBackgroundColor: extra.disabledContainer,
          disabledForegroundColor: extra.disabledForeground,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: elevation,
        focusElevation: elevation,
        hoverElevation: elevation,
        highlightElevation: elevation,
        disabledElevation: 0,
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: cardShape,
        color: modalSurface,
        elevation: elevation,
        shadowColor: shadow,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        shape: cardShape,
        backgroundColor: modalSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: colors.onSurface),
        actionTextColor: extra.primaryAction,
        disabledActionTextColor: extra.disabledForeground,
        closeIconColor: colors.onSurfaceVariant,
        elevation: elevation,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: modalSurface,
          borderRadius: AppDimensions.controlRadius,
          border: Border.all(color: colors.outlineVariant),
          boxShadow: AppSurface.shadows(colors),
        ),
        textStyle: text.labelMedium?.copyWith(color: colors.onSurface),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        elevation: elevation,
        shadowColor: shadow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: AppDimensions.iconSize,
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: glass?.control ?? colors.surface,
        constraints: const BoxConstraints(
          minHeight: AppDimensions.controlHeight,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.space16,
          vertical: AppDimensions.space16,
        ),
        hintStyle: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
        labelStyle: text.labelMedium?.copyWith(color: colors.onSurfaceVariant),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => text.labelMedium!.copyWith(
            color: states.contains(WidgetState.error)
                ? extra.error.onContainer
                : states.contains(WidgetState.focused)
                ? extra.primaryAction
                : colors.onSurfaceVariant,
          ),
        ),
        helperStyle: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: extra.error.onContainer),
        border: enabledBorder,
        enabledBorder: enabledBorder,
        focusedBorder: enabledBorder.copyWith(
          borderSide: BorderSide(color: extra.primaryAction, width: 2),
        ),
        disabledBorder: enabledBorder.copyWith(
          borderSide: BorderSide(color: extra.disabledForeground),
        ),
        errorBorder: errorBorder,
        focusedErrorBorder: errorBorder.copyWith(
          borderSide: BorderSide(color: extra.error.onContainer, width: 2),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: extra.primaryAction,
        selectionHandleColor: extra.primaryAction,
        selectionColor: colors.primary.withValues(alpha: 0.30),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: colors.onPrimary,
          backgroundColor: glass == null
              ? colors.primary
              : colors.primary.withAlpha(235),
          disabledForegroundColor: extra.disabledForeground,
          disabledBackgroundColor: extra.disabledContainer,
        ).merge(raisedButton),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style:
            ElevatedButton.styleFrom(
                  foregroundColor: colors.onPrimaryContainer,
                  backgroundColor: colors.primaryContainer,
                  disabledForegroundColor: extra.disabledForeground,
                  disabledBackgroundColor: extra.disabledContainer,
                )
                .merge(raisedButton)
                .copyWith(backgroundBuilder: glass?.buttonLayer(lens: true)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
                  foregroundColor: extra.primaryAction,
                  backgroundColor: glass?.control,
                )
                .merge(button)
                .copyWith(
                  backgroundBuilder: glass?.buttonLayer(lens: true),
                  side: WidgetStateProperty.resolveWith(
                    (states) => BorderSide(
                      color: states.contains(WidgetState.focused)
                          ? extra.primaryAction
                          : glass?.rim ?? colors.outline,
                    ),
                  ),
                ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
                  foregroundColor: colors.onSurface,
                  disabledForegroundColor: extra.disabledForeground,
                  backgroundColor: Colors.transparent,
                )
                .merge(button)
                .copyWith(
                  minimumSize: const WidgetStatePropertyAll(
                    Size.square(AppDimensions.touchTarget),
                  ),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: AppDimensions.space8),
                  ),
                  overlayColor: Pressable.focusOverlay(
                    extra.primaryAction.withValues(alpha: 0.12),
                  ),
                ),
      ),
      iconButtonTheme: IconButtonThemeData(style: pressFeedback),
    );
  }
}
