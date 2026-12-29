import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/notification_providers.dart';
import 'package:UangKu/features/settings/notifications_page.dart';
import 'package:UangKu/theme/app_theme.dart';

class _Storage extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    for (final e in values.entries)
      if (allowList == null || allowList.contains(e.key)) e.key: e.value,
  };
}

PendingNotificationRequest reminder(int id, DateTime at, String body) {
  final due = at.add(const Duration(days: 3));
  return PendingNotificationRequest(
    id,
    'Credit card payment',
    body,
    'card-due/42/${at.millisecondsSinceEpoch}/${due.millisecondsSinceEpoch}',
  );
}

void main() {
  final now = DateTime(2026, 7, 1, 8);
  final first = reminder(
    10000,
    now.add(const Duration(hours: 1)),
    'First card',
  );
  final second = reminder(
    10001,
    now.add(const Duration(days: 1)),
    'Second card',
  );

  test(
    'future cancellations disappear and a dismissed reminder survives a restart',
    () {
      final initial = NotificationInbox.reconcile(
        active: [],
        pending: [second, first],
        saved: null,
        now: now,
      );
      expect(initial.upcoming.map((i) => i.id), [10000, 10001]);
      expect(initial.recent, isEmpty);
      final due = now.add(const Duration(hours: 2));
      final refreshed = NotificationInbox.reconcile(
        active: [],
        pending: [],
        saved: initial.encode(),
        now: due,
      );
      expect(refreshed.recent.single.body, 'First card');
      expect(refreshed.upcoming, isEmpty);
      final expired = NotificationInbox.reconcile(
        active: [],
        pending: [],
        saved: refreshed.encode(),
        now: due.add(const Duration(days: 31)),
      );
      expect(expired.recent, isEmpty);
    },
  );

  test(
    'a card alert still in the tray appears only once alongside other alerts',
    () {
      final scheduled = NotificationInbox.reconcile(
        active: [],
        pending: [first, second],
        saved: null,
        now: now,
      );
      final updated = NotificationInbox.reconcile(
        active: [
          ActiveNotification(
            id: first.id,
            title: first.title,
            body: first.body,
          ),
          const ActiveNotification(
            id: 1,
            title: 'Other',
            body: 'Short',
            bigText: 'Full text',
          ),
        ],
        pending: null,
        saved: scheduled.encode(),
        now: now.add(const Duration(hours: 2)),
      );
      expect(updated.recent.map((e) => e.body), ['Full text', 'First card']);
      expect(updated.upcoming.single.body, 'Second card');
      expect(updated.refreshFailed, isTrue);
    },
  );

  testWidgets(
    'inbox refreshes on resume and keeps history local to the device',
    (tester) async {
      final storage = _Storage();
      var active = [
        const ActiveNotification(id: 1, title: 'Other', bigText: 'Full text'),
      ];
      var pending = [
        reminder(
          10000,
          DateTime.now().add(const Duration(days: 1)),
          'First card',
        ),
        const PendingNotificationRequest(
          42,
          'Another reminder',
          'Other channel',
          null,
        ),
      ];
      ProviderContainer open() => ProviderContainer(
        overrides: [
          appPreferencesStorageProvider.overrideWithValue(storage),
          activeNotificationsProvider.overrideWith((_) async => active),
          pendingNotificationsProvider.overrideWith((_) async => pending),
        ],
      );
      final scope = open();
      addTearDown(scope.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recent notifications'), findsOneWidget);
      expect(find.text('Full text'), findsOneWidget);
      expect(find.text('Upcoming reminders'), findsOneWidget);
      expect(find.text('First card'), findsOneWidget);
      expect(find.text('Other channel'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      pending = [];
      active = [const ActiveNotification(id: 2, title: 'New notification')];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('New notification'), findsOneWidget);
      expect(find.text('Full text'), findsOneWidget);
      expect(find.text('Upcoming reminders'), findsNothing);
      expect(find.text('First card'), findsNothing);

      active = [];
      await tester.tap(find.byTooltip('Refresh notifications'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      final reopened = open();
      addTearDown(reopened.dispose);
      final prefs = reopened.read(appPreferencesProvider.notifier);
      await prefs.load();
      expect(await prefs.snapshot(), isNot(contains(notificationHistoryKey)));
      final subscription = reopened.listen(
        notificationInboxProvider.future,
        (_, _) {},
      );
      final inbox = await subscription.read();
      expect(inbox.recent.map((e) => e.id), unorderedEquals([1, 2]));
      expect(inbox.upcoming, isEmpty);
      subscription.close();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}
