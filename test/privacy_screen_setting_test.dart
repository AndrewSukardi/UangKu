import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:UangKu/features/settings/privacy_screen_setting.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';

void main() {
  const channel = MethodChannel('com.andrew.uangku/appearance');
  final panel = MaterialApp(
    theme: AppTheme.light,
    home: const Scaffold(body: AppSnackBarHost(child: PrivacyScreenSetting())),
  );

  testWidgets('privacy is opt-in and the phone remembers both choices', (
    tester,
  ) async {
    var enabled = false;
    final writes = <bool>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getPrivacyScreen') return enabled;
      if (call.method == 'setPrivacyScreen') {
        enabled = call.arguments as bool;
        writes.add(enabled);
        return null;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    bool selected() =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;
    await tester.pumpWidget(panel);
    await tester.pumpAndSettle();
    expect(selected(), isFalse);
    expect(writes, isEmpty);
    for (final choice in [true, false]) {
      await tester.tap(find.text('Privacy screen'));
      await tester.pumpAndSettle();
      expect(selected(), choice);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(panel);
      await tester.pumpAndSettle();
      expect(selected(), choice);
    }
    expect(writes, [true, false]);
  });

  testWidgets('failed change keeps previous selection and reports the error', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getPrivacyScreen') return true;
      throw PlatformException(code: 'failed');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(panel);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(find.text('Could not save the setting.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unsupported platforms omit the setting', (tester) async {
    await tester.pumpWidget(panel);
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNothing);
  });
}
