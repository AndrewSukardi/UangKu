import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import 'features/home/home_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/onboarding/setup_progress.dart';
import 'features/wallet/wallet_page.dart';
import 'features/chart/chart_page.dart';
import 'features/more/more_page.dart';
import 'features/sheet/action_sheet.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/core/app_motion.dart';

StatefulShellBranch addBraches(String path, Widget page) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        builder: (context, state) {
          return OnboardingGate(child: page);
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

class MainPageShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageShell({super.key, required this.navigationShell});

  @override
  State<MainPageShell> createState() => _MainPageShellState();
}

class _MainPageShellState extends State<MainPageShell> {
  bool _navVisible = true;
  Animation<double> _walletChooser = kAlwaysDismissedAnimation;
  bool get _onWalletTab => widget.navigationShell.currentIndex == 1;
  bool get _onMoreTab => widget.navigationShell.currentIndex == 3;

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
    if (_onWalletTab || _onMoreTab) return false;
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
    final navVisible = _onWalletTab
        ? MediaQuery.viewInsetsOf(context).bottom == 0
        : _navVisible;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<WalletChooserNotification>(
            onNotification: (notification) {
              if (_onWalletTab) {
                setState(() => _walletChooser = notification.progress);
              }
              return true;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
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
                  child: _buildBottomBar(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    return FloatingBottomBar(
      collapse: _onWalletTab ? _walletChooser : kAlwaysDismissedAnimation,
      selectedIndex: widget.navigationShell.currentIndex,
      onSelected: _onTap,
      destinations: [
        (
          label: context.tr('Overview'),
          icon: PhosphorIconsRegular.house,
          selectedIcon: PhosphorIconsFill.house,
        ),
        (
          label: context.tr('Wallet'),
          icon: PhosphorIconsRegular.creditCard,
          selectedIcon: PhosphorIconsBold.creditCard,
        ),
        (
          label: context.tr('Analytics'),
          icon: PhosphorIconsRegular.chartPieSlice,
          selectedIcon: PhosphorIconsFill.chartPieSlice,
        ),
        (
          label: context.tr('More'),
          icon: PhosphorIconsRegular.circlesFour,
          selectedIcon: PhosphorIconsFill.circlesFour,
        ),
      ],
      action: _buildAddAction(context),
    );
  }

  Widget _buildAddAction(BuildContext context) {
    return Semantics(
      label: context.tr('Add transaction'),
      button: true,
      child: Pressable(
        pressedScale: 0.9,
        onTap: () => TransactionPage.open(context),
        onLongPress: () {
          HapticFeedback.mediumImpact();
          QuickAddSheet.show(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: FloatingBottomBar.verticalInset,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.primary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                PhosphorIconsBold.plus,
                size: AppDimensions.space16,
                color: context.colors.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
