import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:UangKu/core/database/card_billing.dart';

class NotificationService {
  static const cardPrefix = 'card-due/';
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  // Notification actions can be opened while startup is still in progress.
  static Future<void>? _initialization;
  static Future<void> initialize() => _initialization ??= _initialize();

  static Future<void> _initialize() async {
    if (!supported) return;
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: darwin,
      macOS: darwin,
    );

    await plugin.initialize(settings: settings);
  }

  static Future<bool> requestPermission() async {
    if (!supported) return false;
    try {
      await initialize();
      return await plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          await plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true, badge: true) ??
          await plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true, badge: true) ??
          false;
    } catch (error) {
      debugPrint('Could not request notification permission: $error');
      return false;
    }
  }

  static Future<List<ActiveNotification>> activeNotifications() async {
    if (!supported) return const [];
    await initialize();
    return plugin.getActiveNotifications();
  }

  static Future<List<PendingNotificationRequest>> pendingNotifications() async {
    if (!supported) return const [];
    await initialize();
    await _sync;
    return plugin.pendingNotificationRequests();
  }

  // Serialize changes so an older batch cannot restore paid or disabled alerts.
  static Future<void> _sync = Future.value();
  static Future<void> syncCardAlerts(List<CardAlert> alerts) => _sync = _sync
      .then((_) => _replaceCardAlerts(alerts))
      .catchError(
        (Object e) => debugPrint('Could not schedule card reminders: $e'),
      );

  static Future<void> _replaceCardAlerts(List<CardAlert> alerts) async {
    if (!supported) return;
    await initialize();
    const prefix = cardPrefix;
    final pending = await plugin.pendingNotificationRequests();
    final occupied = {for (final p in pending) p.id};
    final other = pending
        .where((p) => !(p.payload?.startsWith(prefix) ?? false))
        .length;
    // Keep the earliest notifications within the iOS pending request limit.
    final slots = defaultTargetPlatform == TargetPlatform.android ? 450 : 64;
    final now = DateTime.now();
    final wanted = {
      for (final a
          in alerts
              .where((a) => a.at.isAfter(now))
              .take((slots - other).clamp(0, slots)))
        '$prefix${a.walletId}/${a.at.millisecondsSinceEpoch}/${a.due.millisecondsSinceEpoch}':
            a,
    };
    String body(CardAlert a) => tr('{0} is due on {1}. Check your statement.', [
      a.name,
      DateFormat.yMMMd().format(a.due),
    ]);
    for (final request in pending) {
      final key = request.payload;
      if (key == null || !key.startsWith(prefix)) continue;
      final alert = wanted[key];
      if (alert != null &&
          request.body == body(alert) &&
          request.title == tr('Credit card payment')) {
        wanted.remove(key);
      } else {
        await plugin.cancel(id: request.id);
      }
    }
    if (wanted.isEmpty) return;
    // A delivered request is no longer pending. Reusing its ID can overwrite
    // a notification still visible on the phone.
    try {
      occupied.addAll(
        (await plugin.getActiveNotifications()).map((a) => a.id).nonNulls,
      );
    } catch (error) {
      debugPrint('Could not check active notification IDs: $error');
    }
    var id = 10000;
    for (final entry in wanted.entries) {
      while (occupied.contains(id)) {
        id++;
      }
      final alert = entry.value;
      // Construct the wall time in the device zone before converting the
      // one-shot instant. This covers WIB, WITA and WIT without a fixed offset.
      await plugin.zonedSchedule(
        id: id++,
        title: tr('Credit card payment'),
        body: body(alert),
        payload: entry.key,
        scheduledDate: tz.TZDateTime.from(alert.at, tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'card_due',
            tr('Credit card payments'),
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
      );
    }
  }

  static Future<void> showTestNotification() async {
    if (!await requestPermission()) return;
    final details = AndroidNotificationDetails(
      'test_channel',
      tr('Test Notifications'),
      channelDescription: tr('Testing notifications'),
      importance: Importance.max,
      priority: Priority.high,
    );
    await plugin.show(
      id: 0, //DateTime.now().millisecondsSinceEpoch ~/ 1000
      title: tr('Hello Flutter 👋'),
      body: tr('This is a test notification'),
      notificationDetails: NotificationDetails(android: details),
    );
  }
}
