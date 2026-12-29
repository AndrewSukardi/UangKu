import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/number_pad.dart';

void main() {
  Future<void> showPad(WidgetTester tester, AmountEntryController controller) {
    controller.open();
    addTearDown(controller.dispose);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: NumberPad(controller: controller)),
      ),
    );
  }

  final backspace = find.byTooltip('Backspace');
  const interval = Duration(milliseconds: 100);

  testWidgets('backspace taps once and repeats only while held', (
    tester,
  ) async {
    final pad = AmountPadController(initialValue: 12345);
    await showPad(tester, pad);
    await tester.tap(backspace);
    await tester.pump(const Duration(seconds: 1));
    expect(pad.rawExpr, '1234');

    final hold = await tester.startGesture(tester.getCenter(backspace));
    await tester.pump(kLongPressTimeout);
    expect(pad.rawExpr, '123');
    await tester.pump(interval);
    expect(pad.rawExpr, '12');
    await tester.pump(interval);
    expect(pad.rawExpr, '1');
    await hold.up();
    await tester.pump(const Duration(seconds: 1));
    expect(pad.rawExpr, '1');
  });

  testWidgets('backspace stops repeating at the start of an expression', (
    tester,
  ) async {
    final pad = AmountPadController(initialValue: 1);
    pad.tapOperator('+');
    pad.tapDigit('2');
    await showPad(tester, pad);
    final hold = await tester.startGesture(tester.getCenter(backspace));
    await tester.pump(kLongPressTimeout);
    expect(pad.rawExpr, '1+');
    await tester.pump(interval);
    expect(pad.rawExpr, '1');
    await tester.pump(interval);
    expect(pad.rawExpr, isEmpty);
    pad.tapDigit('9');
    await tester.pump(interval);
    await hold.up();
    expect(pad.rawExpr, '9');
  });

  testWidgets('backspace removes the decimal separator and stops on cancel', (
    tester,
  ) async {
    final input = TextEditingController(text: '12,3');
    addTearDown(input.dispose);
    await showPad(tester, DecimalAmountPadController(input, () => 2));
    final hold = await tester.startGesture(tester.getCenter(backspace));
    await tester.pump(kLongPressTimeout);
    expect(input.text, '12,');
    await tester.pump(interval);
    expect(input.text, '12');
    await hold.cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(input.text, '12');
  });
}
