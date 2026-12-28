import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/services/notification_service.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';

final activeNotificationsProvider =
    FutureProvider.autoDispose<List<ActiveNotification>>(
      (ref) => NotificationService.activeNotifications(),
    );

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(activeNotificationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Notifications')),
        actions: [
          if (kDebugMode && NotificationService.supported)
            IconButton(
              tooltip: context.tr('Test Notification'),
              onPressed: NotificationService.showTestNotification,
              icon: const Icon(PhosphorIconsRegular.bellRinging),
            ),
          IconButton(
            tooltip: context.tr('Refresh notifications'),
            onPressed: () => ref.invalidate(activeNotificationsProvider),
            icon: const Icon(PhosphorIconsRegular.arrowsClockwise),
          ),
        ],
      ),
      body: SafeArea(
        child: notifications.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              Center(child: Text(context.tr('Could not load notifications.'))),
          data: (items) {
            if (items.isEmpty) {
              return Center(
                child: Text(context.tr('No active notifications.')),
              );
            }
            return ListView.separated(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space16,
                bottom: AppDimensions.space24,
              ),
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppDimensions.space8),
              itemBuilder: revealItems((context, index) {
                final notification = items[index];
                final body = notification.bigText ?? notification.body;
                return FormFieldSurface(
                  child: ListTile(
                    leading: Icon(
                      PhosphorIconsRegular.bell,
                      color: context.extra.primaryAction,
                    ),
                    title: Text(
                      notification.title ?? context.tr('Notification'),
                    ),
                    subtitle: body == null || body.isEmpty ? null : Text(body),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}
