import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/services/backup/backup_appearance.dart';

import 'package:UangKu/features/settings/launcher_icon_setting.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';

void main() {
  test('old Glass icon backups restore Aqua and preserve privacy', () {
    final restored = BackupAppearance.parse({'icon': 'glass', 'privacy': true});
    expect(restored.icon, LauncherIcon.aqua);
    expect(restored.privacy, isTrue);
  });

  testWidgets('previews launcher colors before applying a native icon change', (
    tester,
  ) async {
    const channel = MethodChannel('com.andrew.uangku/appearance');
    final messenger = tester.binding.defaultBinaryMessenger;
    var activeIcon = 'aqua';
    final changes = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getIcon') return activeIcon;
      if (call.method == 'setIcon') {
        activeIcon = call.arguments as String;
        changes.add(activeIcon);
        return null;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: LauncherIconSetting())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aqua'), findsOneWidget);

    await tester.tap(find.text('App icon'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Image),
      ),
      findsNWidgets(3),
    );
    expect(find.byIcon(PhosphorIconsFill.checkCircle), findsNothing);
    final choices = tester.widgetList<PickerChoiceRow>(
      find.byType(PickerChoiceRow),
    );
    expect(choices.map((row) => (row.title as Text).data), [
      'White',
      'Aqua',
      'Midnight',
    ]);
    await tester.tap(find.text('Midnight'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Aqua'), findsOneWidget);

    for (final label in ['White', 'Midnight', 'Aqua']) {
      await tester.tap(find.text('App icon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
    expect(changes, ['white', 'midnight', 'aqua']);
  });
}
