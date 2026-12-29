import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/home/home_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/onboarding/setup_progress.dart';
import 'features/wallet/wallet_page.dart';
import 'features/chart/chart_page.dart';
import 'features/more/more_page.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/glass.dart';

StatefulShellBranch addBraches(String path, Widget page) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        builder: (context, state) {
          return PageBackdrop(child: OnboardingGate(child: page));
        },
      ),
    ],
  );
}

final router = GoRouter(
  initialLocation: '/home',

  routes: [
    GoRoute(path: '/target', redirect: (_, _) => '/more'),
    GoRoute(path: '/chart', redirect: (_, _) => '/analytics'),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        // Keep the branch navigator mounted so Android Back reaches PopScope.
        return Consumer(
          builder: (_, ref, _) => ref.watch(setupRequiredProvider)
              ? navigationShell
              : MainPageShell(navigationShell: navigationShell),
        );
      },
      branches: [
        addBraches('/home', const HomePage()),
        addBraches('/wallet', const WalletPage()),
        addBraches('/analytics', const AnalyticsPage()),
        addBraches('/more', const MorePage()),
      ],
    ),
  ],
);

class MainPageShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageShell({super.key, required this.navigationShell});

  @override
  ConsumerState<MainPageShell> createState() => _MainPageShellState();
}

class _MainPageShellState extends ConsumerState<MainPageShell> {
  bool _navVisible = true;
  Animation<double> _walletChooser = kAlwaysDismissedAnimation;
  bool get _onWalletTab => widget.navigationShell.currentIndex == 1;

  void _onTap(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  void didUpdateWidget(MainPageShell old) {
    super.didUpdateWidget(old);
    if (old.navigationShell.currentIndex !=
        widget.navigationShell.currentIndex) {
      _navVisible = true;
      _walletChooser = kAlwaysDismissedAnimation;
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (_onWalletTab && !_walletChooser.isDismissed) return false;
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is! ScrollUpdateNotification) return false;

    final m = n.metrics;
    final delta = n.scrollDelta ?? 0;
    final atTop = m.pixels <= m.minScrollExtent + 1;
    final atBottom = m.pixels >= m.maxScrollExtent - 1;

    bool? visible;
    if (atTop) {
      visible = true;
    } else if (atBottom) {
      visible = delta < 0;
    } else if (delta > 1) {
      visible = false;
    } else if (delta < -1) {
      visible = true;
    }

    if (visible != null && visible != _navVisible) {
      setState(() => _navVisible = visible!);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.transitionFor(context);
    ref.listen(navigationVisibilityProvider, (_, _) {
      // Start each visibility mode with the dock in view.
      _navVisible = true;
    });
    final hideOnScroll =
        ref.watch(navigationVisibilityProvider) ==
        NavigationVisibility.hideOnScroll;
    final navVisible =
        (!hideOnScroll || _navVisible) &&
        (!_onWalletTab || MediaQuery.viewInsetsOf(context).bottom == 0);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<WalletChooserNotification>(
            onNotification: (notification) {
              if (_onWalletTab) {
                setState(() {
                  _walletChooser = notification.progress;
                  _navVisible = true;
                });
              }
              return true;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: hideOnScroll ? _onScroll : null,
              child: widget.navigationShell,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !navVisible,
              child: AnimatedSlide(
                offset: navVisible ? Offset.zero : const Offset(0, 1.2),
                duration: duration,
                curve: navVisible ? Curves.easeOutCubic : Curves.easeInOutCubic,
                child: AnimatedOpacity(
                  opacity: navVisible ? 1 : 0,
                  duration: duration,
                  curve: Curves.easeInOut,
                  child: MainNavigationBar(
                    layout: ref.watch(navigationLayoutProvider),
                    collapse: _onWalletTab
                        ? _walletChooser
                        : kAlwaysDismissedAnimation,
                    selectedIndex: widget.navigationShell.currentIndex,
                    onSelected: _onTap,
                    onAdd: () => TransactionPage.open(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
