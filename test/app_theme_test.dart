import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_surface.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/wallet_card.dart';

double _contrast(Color foreground, Color background) {
  final first = foreground.computeLuminance() + 0.05;
  final second = background.computeLuminance() + 0.05;
  return first > second ? first / second : second / first;
}

void main() {
  testWidgets('wallet and setup choices use the selected filter colors', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                FilterPill(label: 'All', selected: true, onPressed: () {}),
                for (final asField in [true, false])
                  ChoiceTile(
                    asField: asField,
                    selected: true,
                    onTap: () {},
                    child: const Text('Cash'),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final colors = theme.colorScheme;
      final buttons = tester.widgetList<ButtonStyleButton>(
        find.bySubtype<ButtonStyleButton>(),
      );
      expect(buttons, hasLength(3));
      for (final button in buttons) {
        final style = button.style!;
        expect(style.backgroundColor!.resolve({}), colors.primaryContainer);
        expect(style.foregroundColor!.resolve({}), colors.onPrimaryContainer);
        expect(style.side!.resolve({}), BorderSide(color: colors.primary));
        expect(style.side!.resolve({WidgetState.focused})!.width, 2);
      }
    }
  });

  testWidgets('navigation buttons use the shared Phosphor icons', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Row(children: [BackButton(), CloseButton()]),
        ),
      ),
    );

    for (final data in [PhosphorIconsBold.caretLeft, PhosphorIconsBold.x]) {
      expect(
        tester.getSize(find.byIcon(data)),
        const Size.square(AppDimensions.iconSize),
      );
    }
  });

  testWidgets('themed buttons use press feedback and respect reduced motion', (
    tester,
  ) async {
    var taps = 0;
    for (final reduceMotion in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: Scaffold(
            body: FilledButton(
              onPressed: () => taps++,
              child: const Text('Save'),
            ),
          ),
        ),
      );
      final label = find.text('Save');
      final restingWidth = tester.getRect(label).width;
      final gesture = await tester.startGesture(tester.getCenter(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.getRect(label).width,
        closeTo(restingWidth * (reduceMotion ? 1 : 0.96), 0.01),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(label).width, closeTo(restingWidth, 0.01));
    }
    expect(taps, 2);
  });

  testWidgets('A focused field keeps its value when the system theme changes', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    final controller = TextEditingController();
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    addTearDown(controller.dispose);
    dispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: Scaffold(
          body: Column(
            children: [
              AppField.text(label: 'Name', controller: controller),
              const WalletCardSurface(
                tint: Colors.green,
                child: Text('Wallet'),
              ),
            ],
          ),
        ),
      ),
    );

    final field = find.byType(TextField);
    await tester.enterText(field, 'Savings');
    BoxDecoration fieldSurface() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(FormFieldSurface),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    BoxDecoration walletSurface() =>
        tester
                .widget<Container>(
                  find.descendant(
                    of: find.byType(WalletCardSurface),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    final light = AppTheme.light.colorScheme;
    expect(fieldSurface().boxShadow, AppSurface.shadows(light));
    expect(fieldSurface().boxShadow, isNotEmpty);
    expect(walletSurface().boxShadow, fieldSurface().boxShadow);
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    expect(Theme.of(tester.element(field)).brightness, Brightness.dark);
    final dark = AppTheme.dark.colorScheme;
    expect(fieldSurface().color, dark.surface);
    expect(fieldSurface().border, Border.all(color: dark.outlineVariant));
    expect(fieldSurface().boxShadow, isEmpty);
    expect(walletSurface().boxShadow, isEmpty);
    final tint = walletSurface().gradient! as LinearGradient;
    for (final color in tint.colors) {
      expect(_contrast(dark.onSurface, color), greaterThanOrEqualTo(4.5));
    }
    expect(find.text('Savings'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
  });

  testWidgets(
    'wallet card tints keep supporting text readable in both themes',
    (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Column(
                children: [
                  WalletCardSurface(child: Text('Overview')),
                  WalletCardSurface(
                    tint: Colors.black,
                    child: Text('Dark wallet tint'),
                  ),
                  WalletCardSurface(
                    tint: Colors.white,
                    child: Text('Light wallet tint'),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final containers = find.descendant(
          of: find.byType(WalletCardSurface),
          matching: find.byType(Container),
        );
        final colors = theme.colorScheme;
        final extra = theme.extension<ExtraColors>()!;
        final washes = tester
            .widgetList<Container>(containers)
            .map(
              (container) =>
                  ((container.decoration! as BoxDecoration).gradient!
                          as LinearGradient)
                      .colors,
            );
        expect(washes.first.first, colors.primaryContainer);
        for (final stops in washes) {
          for (final background in stops) {
            for (final foreground in [
              colors.onSurfaceVariant,
              extra.mint.foreground,
              extra.rose.foreground,
            ]) {
              expect(
                _contrast(foreground, background),
                greaterThanOrEqualTo(4.5),
              );
            }
          }
        }
      }
    },
  );

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    test(
      'Aqua colors and component contrast in ${theme.brightness.name} mode',
      () {
        final colors = theme.colorScheme;
        final extra = theme.extension<ExtraColors>()!;
        final button = theme.filledButtonTheme.style!;
        final enabledBackground = button.backgroundColor!.resolve({})!;
        final enabledForeground = button.foregroundColor!.resolve({})!;
        final secondary = theme.textButtonTheme.style!;

        expect(enabledBackground, const Color(0xFF59C7D8));
        expect(enabledForeground, const Color(0xFF10343B));
        expect(secondary.foregroundColor!.resolve({}), colors.onSurface);
        expect(secondary.backgroundColor!.resolve({}), Colors.transparent);
        expect(secondary.elevation!.resolve({}), 0);
        expect(
          secondary.minimumSize!.resolve({}),
          const Size.square(AppDimensions.touchTarget),
        );
        expect(
          _contrast(enabledForeground, enabledBackground),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          button.backgroundColor!.resolve({WidgetState.disabled}),
          extra.disabledContainer,
        );
        final elevation = AppSurface.elevation(colors);
        expect(button.elevation!.resolve({}), elevation);
        expect(button.elevation!.resolve({WidgetState.disabled}), 0);
        expect(theme.cardTheme.elevation, elevation);
        expect(theme.dialogTheme.elevation, elevation);
        expect(theme.bottomSheetTheme.modalElevation, elevation);
        expect(
          theme.dialogTheme.backgroundColor,
          theme.brightness == Brightness.dark
              ? colors.surfaceContainer
              : colors.surface,
        );
        final overlay = theme.dialogTheme.backgroundColor!;
        expect(theme.bottomSheetTheme.modalBackgroundColor, overlay);
        expect(theme.popupMenuTheme.color, overlay);
        expect(theme.snackBarTheme.backgroundColor, overlay);
        expect((theme.tooltipTheme.decoration as BoxDecoration).color, overlay);
        for (final foreground in [
          theme.snackBarTheme.contentTextStyle!.color!,
          theme.snackBarTheme.actionTextColor!,
          theme.tooltipTheme.textStyle!.color!,
        ]) {
          expect(_contrast(foreground, overlay), greaterThanOrEqualTo(4.5));
        }
        expect(
          _contrast(colors.onInverseSurface, colors.inverseSurface),
          greaterThanOrEqualTo(4.5),
        );
        expect(theme.textTheme.bodyLarge?.fontSize, 16);
        expect(theme.textTheme.headlineLarge?.fontSize, 28);
        expect(theme.appBarTheme.titleTextStyle, theme.textTheme.titleMedium);
        expect(theme.appBarTheme.titleTextStyle?.color, colors.onSurface);

        final input = theme.inputDecorationTheme;
        expect(input.fillColor, colors.surface);
        for (final border in [
          FormFieldSurface.restingBorder,
          input.enabledBorder,
          input.disabledBorder,
          input.focusedBorder,
          input.errorBorder,
          input.focusedErrorBorder,
        ]) {
          final radius = (border as OutlineInputBorder).borderRadius;
          expect(radius, AppDimensions.controlRadius);
          for (final height in [
            AppDimensions.touchTarget,
            AppDimensions.controlHeight,
          ]) {
            final field = radius.toRRect(Rect.fromLTWH(0, 0, 320, height));
            expect(field.scaleRadii().tlRadiusX, height / 2);
          }
        }
        expect(
          _contrast(input.enabledBorder!.borderSide.color, input.fillColor!),
          greaterThanOrEqualTo(3),
        );
        expect(
          _contrast(input.focusedBorder!.borderSide.color, input.fillColor!),
          greaterThanOrEqualTo(3),
        );

        for (final surface in [
          theme.scaffoldBackgroundColor,
          colors.surface,
          colors.secondaryContainer,
          colors.primaryContainer,
        ]) {
          expect(
            _contrast(colors.onSurface, surface),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrast(colors.onSurfaceVariant, surface),
            greaterThanOrEqualTo(4.5),
          );
        }

        for (final pair in [
          extra.aqua,
          extra.mint,
          extra.lavender,
          extra.peach,
          extra.blue,
          extra.rose,
          extra.success,
          extra.warning,
          extra.error,
          extra.info,
        ]) {
          expect(
            _contrast(pair.onContainer, pair.container),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );
  }
}
