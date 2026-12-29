import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'router.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/core/providers/notification_providers.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/services/notification_service.dart';
import 'package:UangKu/widgets/launch_splash.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final artwork = loadLaunchArtwork();
  final container = ProviderContainer();
  await _loadPreferences(container);
  Intl.defaultLocale = container.read(appLanguageProvider).locale.languageCode;
  final splash = await artwork;
  if (splash == null) await _prepareApp();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: splash == null
          ? const MyApp()
          : LaunchSplash(
              artwork: splash,
              prepareApp: _prepareApp,
              child: const MyApp(),
            ),
    ),
  );
}

Future<void> _prepareApp() async {
  unawaited(_initializeNotifications());
  // The local intl data initializes all supported locales in one call.
  await initializeDateFormatting();
}

Future<void> _initializeNotifications() async {
  try {
    await NotificationService.initialize();
  } catch (error) {
    debugPrint('Could not initialize notifications: $error');
  }
}

Future<void> _loadPreferences(ProviderContainer container) async {
  try {
    final prefs = container.read(appPreferencesProvider.notifier);
    await prefs.load();
    await BackupData.finishPendingRestore(
      container.read(appDatabaseProvider),
      prefs,
    );
  } catch (error) {
    debugPrint('Could not load app preferences: $error');
  }
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});
  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  Timer? _dayChange;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(appLanguageProvider, (previous, language) {
      Intl.defaultLocale = language.locale.languageCode;
      if (previous != null) ref.invalidate(cardAlertsProvider);
    }, fireImmediately: true);
    ref.listenManual(
      appThemeModeProvider,
      (_, mode) => unawaited(syncNativeSplashTheme(mode)),
      fireImmediately: true,
    );
    if (NotificationService.supported) {
      // Remember the phone's schedule even when the inbox has never opened.
      ref.listenManual(notificationInboxProvider, (_, _) {});
      ref.listenManual(cardAlertsProvider, (_, next) {
        next.whenData((alerts) async {
          await NotificationService.syncCardAlerts(alerts);
          if (mounted) refreshNotifications(ref);
        });
        if (next.hasError) {
          debugPrint('Could not load card reminders: ${next.error}');
        }
      }, fireImmediately: true);
    }
    _postDue(); // app start
  }

  @override
  void dispose() {
    _dayChange?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDay();
    }
  }

  void _refreshDay() {
    ref.invalidate(localDayProvider);
    ref.invalidate(budgetProgressProvider);
    ref.invalidate(walletBalancesProvider);
    ref.invalidate(walletBalanceProvider);
    ref.invalidate(creditCardsProvider);
    ref.invalidate(cardAlertsProvider);
    _postDue();
  }

  Future<void> _postDue() async {
    _dayChange?.cancel();
    final now = DateTime.now();
    _dayChange = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _refreshDay,
    );
    try {
      await ref.read(plansDaoProvider).postDueCardPayments();
      await ref.read(transactionsDaoProvider).postDueRecurring();
    } catch (e) {
      debugPrint('post due failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    final timeFormat = ref.watch(timeFormatProvider);
    final appearance = ref.watch(appAppearanceProvider);
    return MaterialApp.router(
      locale: ref.watch(appLanguageProvider).locale,
      supportedLocales: AppLanguage.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(alwaysUse24HourFormat: timeFormat == AppTimeFormat.hour24),
        child: child!,
      ),
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: AppTheme.light,
      darkTheme: appearance.isGlass ? AppTheme.glassDark : AppTheme.dark,
      highContrastTheme: AppTheme.light,
      highContrastDarkTheme: AppTheme.dark,
      themeMode: appearance.mode,
      themeAnimationDuration: reduceMotion
          ? Duration.zero
          : AppMotion.transition,
    );
  }
}
