import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/notification_providers.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/notification_service.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/section_heading.dart';

export 'package:UangKu/core/providers/notification_providers.dart'
    show activeNotificationsProvider, pendingNotificationsProvider;

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  late final AppLifecycleListener _lifecycle;
  Timer? _nextReminder;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    ref.listenManual(notificationInboxProvider, (_, next) {
      next.whenData((inbox) {
        _nextReminder?.cancel();
        final at = inbox.upcoming.firstOrNull?.at;
        if (at != null) {
          _nextReminder = Timer(
            at.difference(DateTime.now()) + const Duration(seconds: 1),
            _refresh,
          );
        }
      });
    }, fireImmediately: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  void _refresh() {
    if (mounted) refreshNotifications(ref);
  }

  @override
  void dispose() {
    _nextReminder?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.watch(notificationInboxProvider);
    final time = ref.watch(timeFormatProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Notifications')),
        actions: [
          if (kDebugMode && NotificationService.supported)
            IconButton(
              tooltip: context.tr('Test Notification'),
              onPressed: () async {
                await NotificationService.showTestNotification();
                _refresh();
              },
              icon: const Icon(PhosphorIconsRegular.bellRinging),
            ),
          IconButton(
            tooltip: context.tr('Refresh notifications'),
            onPressed: _refresh,
            icon: const Icon(PhosphorIconsRegular.arrowsClockwise),
          ),
        ],
      ),
      body: SafeArea(
        child: notifications.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              Center(child: Text(context.tr('Could not load notifications.'))),
          data: (inbox) {
            if (inbox.recent.isEmpty && inbox.upcoming.isEmpty) {
              return Center(
                child: Text(
                  context.tr(
                    inbox.refreshFailed
                        ? 'Could not load notifications.'
                        : 'No notifications or upcoming reminders.',
                  ),
                ),
              );
            }
            final rows = <Widget>[
              if (inbox.refreshFailed)
                Text(context.tr('Could not refresh all notifications.')),
              if (inbox.recent.isNotEmpty) ...[
                SectionHeading(title: context.tr('Recent notifications')),
                for (final item in inbox.recent)
                  _NotificationTile(item: item, time: time, upcoming: false),
              ],
              if (inbox.upcoming.isNotEmpty) ...[
                SectionHeading(title: context.tr('Upcoming reminders')),
                for (final item in inbox.upcoming)
                  _NotificationTile(item: item, time: time, upcoming: true),
              ],
            ];
            return ListView.separated(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space16,
                bottom: AppDimensions.space24,
              ),
              itemCount: rows.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppDimensions.space8),
              itemBuilder: revealItems((_, index) => rows[index]),
            );
          },
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.time,
    required this.upcoming,
  });

  final InboxItem item;
  final AppTimeFormat time;
  final bool upcoming;

  @override
  Widget build(BuildContext context) {
    final at = item.at;
    final lines = [
      if (item.body?.isNotEmpty ?? false) Text(item.body!),
      if (at != null)
        Text(
          context.tr(item.scheduled ? 'Scheduled for {0}' : 'First seen {0}', [
            '${DateFormat.yMMMd().format(at)} · ${time.format(at)}',
          ]),
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ];
    return FormFieldSurface(
      child: ListTile(
        leading: Icon(
          upcoming ? PhosphorIconsRegular.clock : PhosphorIconsRegular.bell,
          color: context.extra.primaryAction,
        ),
        title: Text(item.title ?? context.tr('Notification')),
        subtitle: lines.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: lines,
              ),
      ),
    );
  }
}
