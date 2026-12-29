import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/glass.dart';
import 'package:UangKu/theme/navigation_glass.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';

void main() {
  testWidgets('compact dock lens compiles as an image filter', (tester) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/navigation_glass.frag',
      );
      final shader = program.fragmentShader();
      if (ui.ImageFilter.isShaderFilterSupported) {
        expect(ui.ImageFilter.shader(shader), isA<ui.ImageFilter>());
      }
      shader.dispose();
    });
  });

  testWidgets(
    'compact dock keeps all actions above the safe area in Glass Dark',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(280, 620);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      final collapse = AnimationController(vsync: tester);
      addTearDown(collapse.dispose);
      for (final layout in NavigationLayout.values) {
        int? selected;
        var added = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.glassDark,
            home: PageBackdrop(
              child: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: MainNavigationBar(
                    layout: layout,
                    collapse: collapse,
                    selectedIndex: 2,
                    onSelected: (index) => selected = index,
                    onAdd: () => added++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final surface = find.byType(NavigationGlass);
        expect(
          find.descendant(of: surface, matching: find.byType(BackdropFilter)),
          findsOneWidget,
        );
        final rect = tester.getRect(surface);
        expect(rect.width, lessThan(280));
        expect(rect.bottom, 586);
        Finder action(String label) => find.bySemanticsLabel(label);
        for (final (index, label) in [
          'Overview',
          'Wallet',
          'Analytics',
          'More',
        ].indexed) {
          final tab = action(label);
          expect(tester.getSize(tab).shortestSide, greaterThanOrEqualTo(48));
          expect(tester.getBottomLeft(tab).dy, lessThanOrEqualTo(586));
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(selected, index);
        }
        final add = action('Add transaction');
        expect(tester.getSize(add).shortestSide, greaterThanOrEqualTo(48));
        if (layout == NavigationLayout.centered) {
          expect(tester.getCenter(add).dx, 140);
        } else {
          expect(
            tester.getCenter(add).dx,
            greaterThan(tester.getCenter(action('More')).dx),
          );
        }
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(added, 1);
        collapse.value = 1;
        await tester.pump();
        expect(surface, findsNothing);
        collapse.value = 0;
        await tester.pumpAndSettle();
        expect(add.hitTestable(), findsOneWidget);
      }
    },
  );
}
