import 'package:UangKu/l10n/app_language.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/features/settings/notifications_page.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/profile_avatar.dart';

class MainHeader extends ConsumerWidget implements PreferredSizeWidget {
  const MainHeader({
    super.key,
    this.title,
    this.backgroundColor,
    this.actions = const [],
  });

  final String? title;
  final Color? backgroundColor;
  final List<Widget> actions;

  static const _height = 8 * AppDimensions.space8;
  static const _avatarSize = AppDimensions.space32 + AppDimensions.space8;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(Widget page) => Navigator.of(
      context,
      rootNavigator: true,
    ).push(AppRoute.slideUp<void>(page));

    final glass = context.glass;
    final headerActions = [
      ...actions,
      IconButton(
        tooltip: context.tr('Notifications'),
        onPressed: () => open(const NotificationsPage()),
        icon: const Icon(PhosphorIconsRegular.bell),
      ),
    ];
    return AppBar(
      automaticallyImplyLeading: false,
      centerTitle: false,
      toolbarHeight: _height,
      backgroundColor: backgroundColor,
      leadingWidth: AppDimensions.space16 + _avatarSize,
      leading: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ProfileAvatar(
          size: _avatarSize,
          backgroundColor: backgroundColor == null
              ? null
              : context.colors.surface,
        ),
      ),
      titleSpacing: AppDimensions.space8,
      titleTextStyle: context.text.titleMedium,
      title: title == null
          ? _HomeGreeting(name: ref.watch(profileNameProvider))
          : Text(title!, maxLines: 1, overflow: TextOverflow.ellipsis),
      actionsPadding: const EdgeInsetsDirectional.only(
        end: AppDimensions.space8,
      ),
      actions: glass == null
          ? headerActions
          : [
              for (final action in headerActions)
                IconButtonTheme(
                  data: IconButtonThemeData(
                    style: context.theme.iconButtonTheme.style?.copyWith(
                      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                      foregroundBuilder: (_, _, icon) =>
                          glass.toolbarIcon(icon ?? const SizedBox.shrink()),
                    ),
                  ),
                  child: action,
                ),
            ],
    );
  }
}

class _HomeGreeting extends StatefulWidget {
  const _HomeGreeting({required this.name});

  final String name;

  @override
  State<_HomeGreeting> createState() => _HomeGreetingState();
}

class _HomeGreetingState extends State<_HomeGreeting> {
  late String _greeting;
  late final Timer _timer;

  String _greetingForHour(int hour) => switch (hour) {
    < 12 => 'Good morning',
    < 18 => 'Good afternoon',
    _ => 'Good evening',
  };

  @override
  void initState() {
    super.initState();
    _greeting = _greetingForHour(DateTime.now().hour);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      final greeting = _greetingForHour(DateTime.now().hour);
      if (_greeting != greeting) setState(() => _greeting = greeting);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.tr(_greeting),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      Text(
        widget.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.titleMedium,
      ),
    ],
  );
}
