import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/services/notification_service.dart';
import 'app_preferences.dart';

final activeNotificationsProvider =
    FutureProvider.autoDispose<List<ActiveNotification>>(
      (ref) => NotificationService.activeNotifications(),
      retry: (_, _) => null,
    );

final pendingNotificationsProvider =
    FutureProvider.autoDispose<List<PendingNotificationRequest>>(
      (ref) => NotificationService.pendingNotifications(),
      retry: (_, _) => null,
    );

void refreshNotifications(WidgetRef ref) {
  ref.invalidate(activeNotificationsProvider);
  ref.invalidate(pendingNotificationsProvider);
}

final notificationInboxProvider = FutureProvider.autoDispose((ref) async {
  final active = ref.watch(activeNotificationsProvider.future);
  final pending = ref.watch(pendingNotificationsProvider.future);
  final results = await (
    active.then<List<ActiveNotification>?>((v) => v, onError: (_) => null),
    pending.then<List<PendingNotificationRequest>?>(
      (v) => v,
      onError: (_) => null,
    ),
  ).wait;
  if (!ref.mounted) throw StateError('Refresh superseded');
  final saved = ref.read(settingProvider(notificationHistoryKey));
  final inbox = NotificationInbox.reconcile(
    active: results.$1,
    pending: results.$2,
    saved: saved,
    now: DateTime.now(),
  );
  final encoded = inbox.encode();
  if (encoded != (saved ?? '[]')) {
    try {
      await ref
          .read(appPreferencesProvider.notifier)
          .set(notificationHistoryKey, encoded);
    } catch (e) {
      debugPrint('Could not save notification history: $e');
    }
  }
  return inbox;
});

class InboxItem {
  const InboxItem(
    this.id,
    this.title,
    this.body,
    this.at, {
    this.scheduled = false,
  });

  final int? id;
  final String? title, body;
  final DateTime? at;
  final bool scheduled;

  static DateTime? reminderTime(String? payload) {
    if (payload == null ||
        !payload.startsWith(NotificationService.cardPrefix)) {
      return null;
    }
    final parts = payload.split('/');
    if (parts.length != 4) return null;
    final time = int.tryParse(parts[2]);
    if (time == null || time.abs() > 8640000000000000) return null;
    return DateTime.fromMillisecondsSinceEpoch(time);
  }
}

class NotificationInbox {
  const NotificationInbox(this.recent, this.upcoming, this.refreshFailed);

  final List<InboxItem> recent, upcoming;
  final bool refreshFailed;

  // Store scheduled times, never claim that the OS delivered a reminder.
  // Generic pending requests have no timestamp and stay in the live list only.
  String encode() => jsonEncode([
    for (final item in recent.followedBy(upcoming))
      if (item.at != null)
        [
          item.id,
          item.title,
          item.body,
          item.at!.millisecondsSinceEpoch,
          item.scheduled,
        ],
  ]);

  static Iterable<InboxItem> _read(String? saved) sync* {
    if (saved == null) return;
    try {
      final records = jsonDecode(saved);
      if (records is! List) return;
      for (final record in records) {
        if (record case [
          int? id,
          String? title,
          String? body,
          int time,
          bool scheduled,
        ]) {
          if (time.abs() <= 8640000000000000) {
            yield InboxItem(
              id,
              title,
              body,
              DateTime.fromMillisecondsSinceEpoch(time),
              scheduled: scheduled,
            );
          }
        }
      }
    } on FormatException {
      // A damaged local cache must not hide live notifications.
    }
  }

  factory NotificationInbox.reconcile({
    required List<ActiveNotification>? active,
    required List<PendingNotificationRequest>? pending,
    required String? saved,
    required DateTime now,
  }) {
    final recent = <InboxItem>[];
    final upcoming = <InboxItem>[];
    final cutoff = now.subtract(const Duration(days: 30));
    for (final item in _read(saved)) {
      if (item.at!.isAfter(now)) {
        // A successful read replaces the entire schedule, including removals.
        if (pending == null) upcoming.add(item);
      } else if (item.at!.isAfter(cutoff)) {
        recent.add(item);
      }
    }
    for (final request in pending ?? const <PendingNotificationRequest>[]) {
      final at = InboxItem.reminderTime(request.payload);
      final item = InboxItem(
        request.id,
        request.title,
        request.body,
        at,
        scheduled: true,
      );
      if (at == null || at.isAfter(now)) {
        upcoming.add(item);
      } else if (at.isAfter(cutoff) &&
          !recent.any((r) => r.id == item.id && r.at == at)) {
        recent.add(item);
      }
    }
    for (final alert in active ?? const <ActiveNotification>[]) {
      final body = alert.bigText ?? alert.body;
      final at = InboxItem.reminderTime(alert.payload);
      // Android omits payloads from active notifications. Match the visible
      // content as well as the ID because the OS may reuse an old ID.
      bool matches(InboxItem r) =>
          r.id == alert.id && r.title == alert.title && r.body == body;
      upcoming.removeWhere(matches);
      if (recent.any(matches)) {
        continue;
      }
      recent.add(
        InboxItem(
          alert.id,
          alert.title,
          body,
          at ?? now,
          scheduled: at != null,
        ),
      );
    }
    recent.sort((a, b) => b.at!.compareTo(a.at!));
    upcoming.sort((a, b) {
      if (a.at == null) return b.at == null ? 0 : 1;
      return b.at == null ? -1 : a.at!.compareTo(b.at!);
    });
    return NotificationInbox(
      recent.take(100).toList(),
      upcoming,
      active == null || pending == null,
    );
  }
}
