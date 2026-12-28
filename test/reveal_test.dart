import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/reveal.dart';

void main() {
  Widget page({bool reduced = false, bool active = true, int count = 3}) =>
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(
          enabled: active,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                for (var i = 0; i < count; i++) ...[
                  const SizedBox(height: 4),
                  Text('Item $i', key: ValueKey(i)),
                  const Divider(),
                ],
              ].staggered(),
            ),
          ),
        ),
      );

  double opacity(WidgetTester tester, int i) {
    final item = find.ancestor(
      of: find.byKey(ValueKey(i)),
      matching: find.byType(Reveal),
    );
    final fade = find.descendant(
      of: item,
      matching: find.byType(FadeTransition),
    );
    return tester.widget<FadeTransition>(fade).opacity.value;
  }

  testWidgets('each item lifts 12 dp and fades over 350 ms, 70 ms apart', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    expect(find.byType(Reveal), findsNWidgets(3));
    final y = tester.getTopLeft(find.byKey(const ValueKey(0))).dy;
    expect(opacity(tester, 0), 0);
    await tester.pump(const Duration(milliseconds: 69));
    expect(
      opacity(tester, 0),
      closeTo(Curves.easeOutCubic.transform(69 / 350), 0.001),
    );
    expect(opacity(tester, 1), 0);
    await tester.pump(const Duration(milliseconds: 70));
    expect(opacity(tester, 1), greaterThan(0));
    expect(opacity(tester, 2), 0);
    await tester.pump(const Duration(milliseconds: 211));
    expect(opacity(tester, 0), 1);
    expect(opacity(tester, 1), lessThan(1));
    expect(
      y - tester.getTopLeft(find.byKey(const ValueKey(0))).dy,
      closeTo(12, 0.01),
    );
    await tester.pump(const Duration(milliseconds: 140));
    expect(opacity(tester, 2), 1);
    await tester.pumpWidget(page(count: 4));
    expect(opacity(tester, 2), 1);
    expect(opacity(tester, 3), 0);
    await tester.pump(AppMotion.reveal);
    expect(opacity(tester, 3), 1);
  });

  testWidgets(
    'reduced motion completes the sequence and cached screens replay on entry',
    (tester) async {
      await tester.pumpWidget(page(reduced: true));
      expect(opacity(tester, 2), 1);
      await tester.pumpWidget(page(active: false));
      await tester.pumpWidget(page());
      expect(opacity(tester, 0), 0);
      await tester.pump(AppMotion.stagger ~/ 2);
      expect(opacity(tester, 0), greaterThan(0));
      expect(opacity(tester, 1), 0);
      await tester.pumpWidget(page(reduced: true));
      expect(opacity(tester, 2), 1);
      await tester.pumpWidget(page());
      expect(opacity(tester, 2), 1);
    },
  );

  testWidgets('separate groups follow layout even in reverse build order', (
    tester,
  ) async {
    Widget tile(int i, double height) => Reveal(
      child: SizedBox(width: 70, height: height, key: ValueKey(i)),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Positioned(top: 100, child: tile(3, 20)),
            Positioned(
              top: 40,
              child: Row(children: [tile(1, 40), tile(2, 20)]),
            ),
            Positioned(top: 0, child: tile(0, 20)),
          ],
        ),
      ),
    );
    await tester.pump(AppMotion.stagger + const Duration(milliseconds: 20));
    expect(opacity(tester, 0), greaterThan(opacity(tester, 1)));
    expect(opacity(tester, 1), greaterThan(0));
    expect(opacity(tester, 1), opacity(tester, 2));
    expect(opacity(tester, 3), 0);
    await tester.pumpAndSettle();
  });

  testWidgets('wraps and grids share timing within each visible row', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            SizedBox(
              width: 160,
              child: Wrap(
                children: [
                  for (var i = 0; i < 4; i++)
                    SizedBox(
                      width: 80,
                      height: 48,
                      key: ValueKey(i),
                      child: const Text('Choice'),
                    ),
                ].staggered(),
              ),
            ),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisExtent: 48,
                ),
                itemCount: 30,
                itemBuilder: revealItems(
                  (_, i) => Text('Tile', key: ValueKey(i + 4)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacity(tester, 0), opacity(tester, 1));
    expect(opacity(tester, 0), greaterThan(opacity(tester, 2)));
    expect(opacity(tester, 2), opacity(tester, 3));
    expect(opacity(tester, 2), greaterThan(opacity(tester, 4)));
    expect(opacity(tester, 4), greaterThan(0));
    expect(opacity(tester, 4), opacity(tester, 5));
    expect(opacity(tester, 4), opacity(tester, 6));
    expect(opacity(tester, 4), greaterThan(opacity(tester, 7)));
    await tester.pump(AppMotion.reveal * 2 - const Duration(milliseconds: 200));
    expect(opacity(tester, 33), 1);
  });

  testWidgets(
    'late data appears before a waiting footer without replaying the heading',
    (tester) async {
      Widget section({required bool loaded}) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            const Text('Title', key: ValueKey(0)),
            if (loaded) const Text('Loaded row', key: ValueKey(1)),
            const Text('Footer', key: ValueKey(2)),
          ].staggered(),
        ),
      );
      await tester.pumpWidget(section(loaded: false));
      await tester.pump(const Duration(milliseconds: 20));
      final title = opacity(tester, 0);
      await tester.pumpWidget(section(loaded: true));
      await tester.pump(AppMotion.stagger);
      expect(opacity(tester, 0), greaterThan(title));
      expect(opacity(tester, 1), greaterThan(0));
      expect(opacity(tester, 2), 0);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('lazy rows start in a fresh batch after a deep jump', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView.builder(
          controller: scroll,
          itemExtent: 60,
          itemCount: 10000,
          itemBuilder: revealItems(
            (context, i) => Text('Item $i', key: ValueKey(i)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    scroll.jumpTo(60000);
    expect(await tester.pumpAndSettle(), lessThan(30));
    expect(opacity(tester, 1000), 1);
    expect(find.byType(Reveal).evaluate().length, lessThan(50));
  });
}
