import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:UangKu/core/assets/profile_avatars.dart';
import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'support/wallet_fixture.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/main.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/settings/notifications_page.dart';
import 'package:UangKu/features/sheet/action_sheet.dart';
import 'package:UangKu/features/target/target_page.dart';
import 'package:UangKu/features/wallet/wallet_carousel_page.dart';
import 'package:UangKu/router.dart' show router;
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/app_surface.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/glass.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/main_header.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/profile_avatar.dart';
import 'package:UangKu/widgets/wallet_card.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

class _MemoryPreferences extends Fake implements SharedPreferencesAsync {
  final values = <String, Object?>{};

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    for (final entry in values.entries)
      if (allowList == null || allowList.contains(entry.key))
        entry.key: entry.value,
  };

  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

Finder get _navigationSurface => find.descendant(
  of: find.byType(FloatingBottomBar),
  matching: find.byType(RaisedSurface),
);

void main() {
  test('app preferences load and persist without opening SQLite', () async {
    final preferences = _MemoryPreferences();
    await preferences.setString(defaultCurrencyKey, 'USD');
    await preferences.setString('startup_animation', 'false');
    await preferences.setString(appThemeModeKey, 'glassLight');
    await preferences.setString(navigationVisibilityKey, 'fullWidth');
    final overrides = [
      appDatabaseProvider.overrideWith(
        (ref) => throw StateError('SQLite opened'),
      ),
      appPreferencesStorageProvider.overrideWithValue(preferences),
    ];
    final first = ProviderContainer(overrides: overrides);
    addTearDown(first.dispose);
    final settings = first.read(appPreferencesProvider.notifier);
    await settings.load();
    expect(first.read(settingProvider(defaultCurrencyKey)), 'USD');
    expect(first.read(settingProvider('startup_animation')), isNull);
    expect(first.read(appAppearanceProvider), AppAppearance.light);
    expect(
      first.read(navigationVisibilityProvider),
      NavigationVisibility.alwaysVisible,
    );
    await settings.set(navigationVisibilityKey, 'floatingDock');
    expect(
      first.read(navigationVisibilityProvider),
      NavigationVisibility.hideOnScroll,
    );
    await settings.set(appThemeModeKey, 'dark');
    await settings.set(profileNameKey, 'Ayu');

    final restarted = ProviderContainer(overrides: overrides);
    addTearDown(restarted.dispose);
    await restarted.read(appPreferencesProvider.notifier).load();
    expect(restarted.read(settingProvider(appThemeModeKey)), 'dark');
    expect(restarted.read(settingProvider(profileNameKey)), 'Ayu');
  });

  test('a fresh database omits the old settings table and its index', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final settingsSchema = await db
        .customSelect(
          "SELECT name FROM sqlite_schema WHERE tbl_name = 'app_settings'",
        )
        .get();
    expect(settingsSchema, isEmpty);
  });

  testWidgets(
    'compact navigation keeps named buttons at narrow widths and large text',
    (tester) async {
      for (final (width, scale) in [(280.0, 1.0), (360.0, 2.0)]) {
        int? tapped;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: FloatingBottomBar(
                    selectedIndex: 2,
                    destinations: [
                      for (final label in [
                        'Overview',
                        'Wallet',
                        'Analytics',
                        'More',
                      ])
                        (
                          label: label,
                          icon: Icons.circle_outlined,
                          selectedIcon: Icons.circle,
                        ),
                    ],
                    onSelected: (index) => tapped = index,
                    action: const Icon(Icons.add),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          find.descendant(of: _navigationSurface, matching: find.byType(Text)),
          findsNothing,
        );
        final chart = find.bySemanticsLabel('Analytics');
        expect(
          tester.getSize(chart).shortestSide,
          greaterThanOrEqualTo(AppDimensions.touchTarget),
        );
        expect(
          tester.getCenter(find.byIcon(Icons.add)),
          tester.getCenter(_navigationSurface),
        );
        await tester.tap(find.bySemanticsLabel('More'));
        await tester.pumpAndSettle();
        expect(tapped, 3);
      }
    },
  );

  testWidgets(
    'separate Add stays outside four tabs and hides for wallet search',
    (tester) async {
      final collapse = AnimationController(vsync: tester);
      addTearDown(collapse.dispose);
      var adds = 0;
      int? tapped;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Center(
            child: SizedBox(
              width: 280,
              child: MainNavigationBar(
                layout: NavigationLayout.separate,
                collapse: collapse,
                selectedIndex: 2,
                onSelected: (index) => tapped = index,
                onAdd: () => adds++,
              ),
            ),
          ),
        ),
      );
      final bar = _navigationSurface.first;
      final add = find.bySemanticsLabel('Add transaction');
      expect(
        tester.getTopLeft(add).dx,
        greaterThan(tester.getTopRight(bar).dx),
      );
      expect(tester.getCenter(add).dy, tester.getCenter(bar).dy);
      for (final (index, label) in [
        'Overview',
        'Wallet',
        'Analytics',
        'More',
      ].indexed) {
        final tab = find.bySemanticsLabel(label);
        expect(
          tester.getSize(tab).shortestSide,
          greaterThanOrEqualTo(AppDimensions.touchTarget),
        );
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tapped, index);
      }
      await tester.longPress(add);
      await tester.pumpAndSettle();
      expect(adds, 0);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(adds, 1);
      collapse.value = .8;
      await tester.pump();
      expect(
        tester.getCenter(bar).dx,
        tester.getCenter(find.byType(MainNavigationBar)).dx,
      );
      expect(find.byIcon(PhosphorIconsBold.plus).hitTestable(), findsNothing);
      collapse.value = 1;
      await tester.pump();
      expect(find.byIcon(PhosphorIconsBold.plus), findsNothing);
      collapse.value = 0;
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget);
    },
  );

  testWidgets('main tabs and wallet entry use shared controls in both themes', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('id_ID');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    router.go('/home');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    Finder navigation(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          widget.properties.label == label,
    );
    final mainPage = find.byWidgetPredicate(
      (widget) => widget is Scaffold && widget.appBar is MainHeader,
    );
    Color pageBackground(Finder page) =>
        tester.widget<Scaffold>(page).backgroundColor ??
        Theme.of(tester.element(page)).scaffoldBackgroundColor;

    void expectHeader({required bool home}) {
      final header = find.byType(MainHeader);
      final avatar = find.descendant(
        of: header,
        matching: find.byType(ProfileAvatar),
      );
      final notifications = find.byTooltip('Notifications');
      final settings = find.byTooltip('Settings');
      expect(header, findsOneWidget);
      expect(avatar, findsOneWidget);
      expect(notifications, findsOneWidget);
      expect(settings, findsNothing);
      expect(
        tester.getCenter(avatar).dx,
        lessThan(tester.getCenter(notifications).dx),
      );
      expect(
        find.descendant(of: header, matching: find.text('Guest')),
        home ? findsOneWidget : findsNothing,
      );
    }

    void expectSelectedTab(String selected) {
      final labels = find.descendant(
        of: _navigationSurface,
        matching: find.byType(Text),
      );
      expect(labels, findsNothing);
      expect(
        tester.widget<Semantics>(navigation(selected)).properties.selected,
        isTrue,
      );
      final add = tester.getRect(navigation('Add transaction'));
      final plus = find.descendant(
        of: _navigationSurface,
        matching: find.byIcon(PhosphorIconsBold.plus),
      );
      expect(tester.widget<Icon>(plus).size, 16);
      expect(
        tester.getCenter(plus),
        offsetMoreOrLessEquals(tester.getCenter(_navigationSurface)),
      );
      final wallet = tester.getRect(navigation('Wallet'));
      final chart = tester.getRect(navigation('Analytics'));
      expect(wallet.center.dx, lessThan(add.center.dx));
      expect(add.center.dx, lessThan(chart.center.dx));
      expect(add.shortestSide, greaterThanOrEqualTo(AppDimensions.touchTarget));
      expect(
        tester.getSize(navigation(selected)).width,
        closeTo(add.width, 0.1),
      );
    }

    for (final brightness in Brightness.values) {
      dispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      expectHeader(home: true);
      final homeBackground = pageBackground(mainPage);
      expect(tester.getSize(_navigationSurface).height, 50);
      expectSelectedTab('Overview');
      await tester.tap(navigation('Add transaction'));
      await tester.pumpAndSettle();
      final transactionPage = find.descendant(
        of: find.byType(TransactionPage),
        matching: find.byType(Scaffold),
      );
      expect(pageBackground(transactionPage), homeBackground);
      final amountSurface = find.descendant(
        of: find.byType(NumberInputBox),
        matching: find.byType(FormFieldSurface),
      );
      expect(amountSurface, findsOneWidget);
      expect(
        find.widgetWithText(NumberInputBox, 'Amount (IDR) *'),
        findsOneWidget,
      );
      final amountTheme = Theme.of(tester.element(amountSurface));
      final amount = tester.widget<Text>(find.text('Rp 0'));
      final prefix = (amount.textSpan! as TextSpan).children!.first;
      expect(
        prefix.style,
        amountTheme.textTheme.bodyLarge!.copyWith(
          color: amountTheme.colorScheme.onSurfaceVariant,
        ),
      );
      expect(
        amount.style?.fontSize,
        amountTheme.textTheme.displayLarge?.fontSize,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      for (final label in ['Wallet', 'Analytics', 'More']) {
        await tester.tap(navigation(label));
        await tester.pumpAndSettle();
        expectSelectedTab(label);
        final title = find.widgetWithText(AppBar, label);
        expect(title, findsOneWidget);
        expect(Theme.of(tester.element(title)).brightness, brightness);
        expectHeader(home: false);
        expect(pageBackground(mainPage), homeBackground);
        if (label == 'Wallet') {
          expect(tester.widget<AppBar>(title).backgroundColor, homeBackground);
          final history = tester.widget<Text>(find.text('History'));
          final seeAll = tester.element(find.text('See all'));
          expect(DefaultTextStyle.of(seeAll).style.color, history.style?.color);
          final menu = find.descendant(
            of: title,
            matching: find.byIcon(PhosphorIconsRegular.squaresFour),
          );
          await tester.tap(menu);
          await tester.pumpAndSettle();
          final chooser = find.byType(WalletCarousel);
          expect(chooser, findsOneWidget);
          expect(pageBackground(mainPage), homeBackground);
          expect(menu, findsOneWidget);
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(chooser, findsNothing);
        }
      }
      await tester.tap(find.text('Categories'));
      await tester.pumpAndSettle();
      final search = find.byType(TextField);
      expect(tester.getTopLeft(search).dx, 16);
      expect(
        find.ancestor(of: search, matching: find.byType(FormFieldSurface)),
        findsOneWidget,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.tap(navigation('Overview'));
      await tester.pumpAndSettle();
    }

    final addInitialBalance = find.widgetWithText(
      TextButton,
      'Add initial balance',
    );
    final balance = find.byKey(const ValueKey('initial-balance'));
    final nameField = find.descendant(
      of: find.byKey(const ValueKey('wallet-name')),
      matching: find.byType(TextField),
    );
    final saveWallet = find.widgetWithText(FilledButton, 'Save Wallet');
    final keypad = find.byType(NumberPad);

    await tester.longPress(find.byIcon(PhosphorIconsBold.plus));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(TransactionPage), findsNothing);
    QuickAddSheet.show(tester.element(find.byType(FloatingBottomBar)));
    await tester.pumpAndSettle();
    final quickAdd = find.byType(BottomSheet);
    expect(
      find.descendant(of: quickAdd, matching: find.byType(Image)),
      findsNothing,
    );
    for (final (label, icon) in [
      ('Add Transaction', PhosphorIconsRegular.receipt),
      ('Loans', PhosphorIconsRegular.handCoins),
      ('Add Category', PhosphorIconsRegular.tag),
      ('Set New Budget', PhosphorIconsRegular.piggyBank),
      ('Add Wallet', PhosphorIconsRegular.wallet),
    ]) {
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, label),
          matching: find.byIcon(icon),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.text('Add Wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Add Wallet'), findsOneWidget);
    expect(navigation('Wallet'), findsNothing);
    expect(balance, findsNothing);
    expect(addInitialBalance, findsOneWidget);
    expect(
      tester.widget<TextField>(nameField).decoration!.hintText,
      'e.g. Cash',
    );
    expect(tester.widget<TextField>(nameField).controller!.text, isEmpty);
    final addEmergency = find.byTooltip('Add emergency fund');
    expect(addEmergency.hitTestable(), findsOneWidget);
    await tester.tap(addEmergency);
    await tester.pumpAndSettle();
    expect(addEmergency, findsNothing);
    await tester.tap(find.byTooltip('Remove emergency fund'));
    await tester.pumpAndSettle();
    expect(addEmergency.hitTestable(), findsOneWidget);
    final addNote = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Add wallet note',
    );
    for (final brightness in Brightness.values) {
      dispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(addInitialBalance));
      final balanceStyle = tester.widget<TextButton>(addInitialBalance).style!;
      final noteStyle = tester.widget<IconButton>(addNote).style!;
      for (final style in [balanceStyle, noteStyle]) {
        expect(
          style.foregroundColor!.resolve({}),
          theme.colorScheme.onSurfaceVariant,
        );
        expect(
          style.iconColor!.resolve({}),
          theme.colorScheme.onSurfaceVariant,
        );
        expect(style.backgroundColor!.resolve({}), theme.colorScheme.surface);
        expect(style.shape!.resolve({}), isA<StadiumBorder>());
        expect(
          style.side!.resolve({}),
          BorderSide(color: theme.colorScheme.outlineVariant),
        );
      }
      expect(
        balanceStyle.textStyle!.resolve({})?.fontSize,
        theme.textTheme.labelSmall?.fontSize,
      );
      expect(
        tester.getSize(addNote),
        const Size.square(AppDimensions.touchTarget),
      );
    }
    await tester.enterText(nameField, 'Reserve');
    await tester.pumpAndSettle();
    await tester.tap(saveWallet);
    await tester.pumpAndSettle();
    expectSelectedTab('Overview');

    await tester.tap(navigation('Wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Add Wallet'), findsOneWidget);
    expect(navigation('Wallet'), findsNothing);

    final walletType = find.text('Wallet type *');
    expect(walletType, findsOneWidget);
    final walletOptions = find.byType(BottomSheet);
    expect(walletOptions, findsNothing);
    Finder tile(String label) => find.widgetWithText(ChoiceTile, label);
    final currency = find.widgetWithText(FormPickerField, 'Currency *');
    final currencyInput = find.descendant(
      of: currency,
      matching: find.byType(FormFieldSurface),
    );
    final currencySurface = tester.widget<FormFieldSurface>(currencyInput);
    expect(find.widgetWithText(TextButton, 'IDR'), findsOneWidget);
    expect(
      tester.getTopLeft(nameField).dy,
      tester.getTopLeft(currencyInput).dy,
    );
    expect(
      tester.getSize(nameField).width,
      closeTo(tester.getSize(currencyInput).width * 2, 1),
    );
    final originalSize = tester.view.physicalSize;
    for (final width in [320.0, originalSize.width]) {
      tester.view.physicalSize = Size(width, originalSize.height);
      await tester.pumpAndSettle();
      final bounds = tester.getRect(currencyInput);
      expect(bounds.top, tester.getTopLeft(nameField).dy);
      final tilesBottom = tester.getBottomLeft(tile('Card')).dy;
      for (final label in ['Wallet name *', 'Currency *']) {
        final header = find.widgetWithText(FormFieldHeader, label);
        expect(
          tester.getTopLeft(header).dy - tilesBottom,
          AppDimensions.space16,
        );
      }
      final code = tester.getRect(
        find.descendant(of: currencyInput, matching: find.text('IDR')),
      );
      final caret = tester.getRect(
        find.descendant(
          of: currencyInput,
          matching: find.byIcon(PhosphorIconsBold.caretDown),
        ),
      );
      expect(code.left - bounds.left, AppDimensions.space16);
      expect(bounds.right - caret.right, AppDimensions.space16);
      expect(code.height, lessThan(bounds.height / 2));
    }
    for (final (label, input) in [
      ('Wallet name *', nameField),
      ('Currency *', currencyInput),
    ]) {
      expect(
        tester.getBottomLeft(find.text(label)).dy,
        lessThan(tester.getTopLeft(input).dy),
      );
    }
    final cashRect = tester.getRect(tile('Cash'));
    var left = cashRect.left;
    for (final (label, glyph) in [
      ('Cash', CategoryGlyph.income),
      ('Bank', CategoryGlyph.bank),
      ('E-Wallet', CategoryGlyph.mobile),
      ('Card', CategoryGlyph.card),
    ]) {
      final option = tile(label);
      final surface = tester.widget<FormFieldSurface>(
        find.descendant(of: option, matching: find.byType(FormFieldSurface)),
      );
      expect(surface.borderRadius, BorderRadius.circular(16));
      final button = tester.widget<TextButton>(
        find.descendant(of: option, matching: find.byType(TextButton)),
      );
      expect(
        button.style!.shape!.resolve({}),
        RoundedRectangleBorder(borderRadius: surface.borderRadius),
      );
      expect(surface.search, currencySurface.search);
      expect(
        tester.getRect(option),
        Offset(left, cashRect.top) & cashRect.size,
      );
      left += cashRect.width + AppDimensions.space8;
      expect(tester.widget<ChoiceTile>(option).selected, label == 'Cash');
      expect(
        tester
            .widget<CategoryEmoji>(
              find.descendant(of: option, matching: find.byType(CategoryEmoji)),
            )
            .glyph,
        glyph,
      );
    }
    await tester.tap(tile('Card'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceTile>(tile('Card')).selected, isTrue);
    expect(addEmergency, findsNothing);
    expect(tester.widget<ChoiceTile>(tile('Cash')).selected, isFalse);
    expect(walletOptions, findsNothing);
    expect(addInitialBalance, findsNothing);
    final creditLimit = find.byKey(const ValueKey('credit-limit'));
    expect(find.text('Add reminders'), findsOneWidget);
    await tester.tap(find.text('Add reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Choose reminders'), findsOneWidget);
    expect(
      find.descendant(of: walletOptions, matching: find.byType(TextField)),
      findsNothing,
    );
    await tester.tap(find.text('1 week before due date'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Choose reminders'), const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(walletOptions, findsNothing);
    expect(find.text('Add reminders'), findsOneWidget);
    final creditInput = find.descendant(
      of: creditLimit,
      matching: find.byType(TextField),
    );
    expect(tester.widget<AppField>(creditLimit).type, AppFieldType.number);
    expect(tester.widget<AppField>(creditLimit).isRequired, isTrue);
    expect(
      tester.getTopLeft(creditLimit).dy,
      greaterThan(tester.getBottomLeft(tile('Card')).dy),
    );
    expect(
      tester.getBottomLeft(creditLimit).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('bank-creditCard'))).dy,
      ),
    );
    await tester.tap(creditInput);
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    expect(find.byTooltip('Clear amount'), findsOneWidget);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    Finder padKey(String label) =>
        find.descendant(of: keypad, matching: find.text(label));
    expect(
      tester.getCenter(padKey('000')).dx,
      lessThan(tester.getCenter(padKey('0')).dx),
    );
    expect(
      tester.getCenter(padKey(',')).dx,
      greaterThan(tester.getCenter(padKey('0')).dx),
    );
    expect(padKey('00'), findsNothing);
    for (final digits in ['1', '000']) {
      await tester.tap(
        find.descendant(of: keypad, matching: find.text(digits)),
      );
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(creditInput).controller!.text, '1.000');
    await tester.tap(find.text('Choose a bank'));
    await tester.pumpAndSettle();
    final bca = find.text('Bank Central Asia');
    final bankRow = find.ancestor(of: bca, matching: find.byType(Pressable));
    expect(
      tester
          .widget<CategoryEmoji>(
            find.descendant(of: bankRow, matching: find.byType(CategoryEmoji)),
          )
          .glyph,
      CategoryGlyph.bank,
    );
    expect(
      find.descendant(of: bankRow, matching: find.byType(IconBadge)),
      findsNothing,
    );
    await tester.tap(bca);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.widgetWithText(FormPickerField, 'Issuing bank *'),
        matching: bca,
      ),
      findsOneWidget,
    );
    final statementDay = find.descendant(
      of: find.byKey(const ValueKey('statement-day')),
      matching: find.byType(TextField),
    );
    final dueDay = find.descendant(
      of: find.byKey(const ValueKey('due-day')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    await tester.enterText(statementDay, '31');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    for (final invalidDay in ['0', '32']) {
      await tester.enterText(dueDay, invalidDay);
      await tester.pumpAndSettle();
      expect(find.text('Enter a day between 1 and 31'), findsOneWidget);
      expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    }
    await tester.enterText(dueDay, '1');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNotNull);
    await tester.enterText(statementDay, '');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    await tester.ensureVisible(tile('Bank'));
    await tester.tap(tile('Bank'));
    await tester.pumpAndSettle();
    final nameRequired = find.text('Wallet name is required');
    expect(find.text('Add reminders'), findsNothing);
    expect(tester.widget<TextField>(nameField).controller!.text, isEmpty);
    expect(nameRequired, findsNothing);
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNull);
    final provider = find.widgetWithText(FormPickerField, 'Bank provider *');
    expect(tester.widget<ChoiceTile>(tile('Bank')).selected, isTrue);
    expect(
      tester.widget<TextField>(nameField).decoration!.hintText,
      'e.g. BCA',
    );
    expect(
      tester
          .widget<CategoryEmoji>(
            find.descendant(of: provider, matching: find.byType(CategoryEmoji)),
          )
          .glyph,
      CategoryGlyph.bank,
    );
    await tester.tap(find.text('Choose a bank'));
    await tester.pumpAndSettle();
    final bankSearch = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Search banks or e-wallets',
    );
    expect(bankSearch.hitTestable(), findsOneWidget);
    expect(
      find.ancestor(of: bankSearch, matching: find.byType(FormFieldSurface)),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    await tester.enterText(nameField, 'Temporary name');
    await tester.pumpAndSettle();
    await tester.tap(tile('Cash'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(nameField).controller!.text,
      'Temporary name',
    );
    await tester.enterText(nameField, '');
    await tester.pumpAndSettle();
    expect(nameRequired, findsOneWidget);
    await tester.enterText(nameField, 'Pocket cash');
    await tester.pumpAndSettle();
    expect(balance, findsNothing);
    final walletColor = find.text('Wallet color *');
    expect(
      find.widgetWithText(FormPickerField, 'Wallet color *'),
      findsOneWidget,
    );
    final addWalletNote = find.byTooltip('Add wallet note');
    expect(
      tester.getCenter(addInitialBalance).dy,
      closeTo(tester.getCenter(addWalletNote).dy, 1),
    );
    expect(
      tester.getBottomLeft(addInitialBalance).dy,
      lessThan(tester.getTopLeft(saveWallet).dy),
    );
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNotNull);
    final titlePosition = tester.getTopLeft(find.text('Add Wallet'));
    final typePosition = tester.getTopLeft(walletType);
    final namePosition = tester.getTopLeft(nameField);
    await tester.tap(addInitialBalance);
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    final scrollOffset = tester.getTopLeft(nameField) - namePosition;
    // With the lower pad the balance can already be fully visible.
    expect(scrollOffset.dy, lessThanOrEqualTo(0));
    expect(tester.getTopLeft(walletType), typePosition + scrollOffset);
    expect(tester.getTopLeft(find.text('Add Wallet')), titlePosition);
    expect(tester.widget<AppField>(balance).type, AppFieldType.number);
    expect(saveWallet.hitTestable(), findsNothing);
    expect(addWalletNote.hitTestable(), findsNothing);
    expect(
      tester.getBottomLeft(balance).dy,
      lessThan(tester.getTopLeft(keypad).dy),
    );
    expect(
      tester.getTopLeft(balance).dy,
      greaterThan(tester.getBottomLeft(walletColor).dy),
    );
    await tester.tap(find.descendant(of: keypad, matching: find.text('9')));
    await tester.tap(find.byTooltip('Remove initial balance'));
    await tester.pumpAndSettle();
    expect(balance, findsNothing);
    expect(keypad, findsNothing);
    await tester.tap(addInitialBalance);
    await tester.pumpAndSettle();
    expect(tester.getRect(balance).left, AppDimensions.space16);
    await tester.tap(find.byTooltip('Hide keypad'));
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    final balanceInput = find.descendant(
      of: balance,
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(balanceInput).readOnly, isTrue);
    expect(
      tester.widget<TextField>(balanceInput).keyboardType,
      TextInputType.none,
    );
    await tester.tap(balanceInput);
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    expect(
      tester.getBottomLeft(balanceInput).dy,
      lessThan(tester.getTopLeft(keypad).dy),
    );
    expect(saveWallet.hitTestable(), findsNothing);
    expect(addWalletNote.hitTestable(), findsNothing);
    expect(find.byTooltip('Show calculator operations'), findsNothing);
    await tester.tap(find.descendant(of: keypad, matching: find.text('9')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(balanceInput).controller!.text, '9');
    await tester.tap(find.byTooltip('Clear amount'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(balanceInput).controller!.text, '0');
    for (final digits in ['2', '000']) {
      await tester.tap(
        find.descendant(of: keypad, matching: find.text(digits)),
      );
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(balanceInput).controller!.text, '2.000');
    expect(tester.widget<FilledButton>(saveWallet).onPressed, isNotNull);
    final drag = await tester.startGesture(tester.getCenter(balanceInput));
    await drag.moveBy(const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(balanceInput).controller!.text, '2.000');
    expect(saveWallet.hitTestable(), findsOneWidget);
    await tester.tap(saveWallet);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Wallet'), findsOneWidget);
    expect(navigation('Wallet'), findsOneWidget);
    expect(find.text('Pocket cash'), findsWidgets);

    final pocketCard = find
        .widgetWithText(WalletCard, 'Pocket cash')
        .hitTestable();
    final history = find.text('History');
    final switchWallet = find.byTooltip('Switch wallet');
    final walletRoute = ModalRoute.of(tester.element(history));
    await tester.drag(history, const Offset(0, 135));
    await tester.pumpAndSettle();
    expect(find.byType(WalletCarousel), findsNothing);
    final bar = tester.getRect(_navigationSurface);
    await tester.longPress(pocketCard);
    await tester.pump();
    await tester.pump();
    await tester.pump((AppMotion.emphasized + AppMotion.transition) ~/ 2);
    final shrinkingBar = tester.getRect(_navigationSurface);
    expect(shrinkingBar.center.dx, bar.center.dx);
    expect(
      shrinkingBar.width,
      inExclusiveRange(AppDimensions.touchTarget, bar.width),
    );
    expect(navigation('Add transaction').hitTestable(), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(WalletCarousel), findsOneWidget);
    final search = find.byKey(const ValueKey('wallet-chooser-search'));
    final searchSurface = find.descendant(
      of: search,
      matching: find.byType(FormFieldSurface),
    );
    expect(_navigationSurface, findsNothing);
    expect(navigation('Overview'), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    final compactSearch = tester.getRect(searchSurface);
    expect(compactSearch.size, const Size.square(AppDimensions.touchTarget));
    expect(compactSearch.center.dx, bar.center.dx);
    expect(compactSearch.bottom, bar.bottom);
    await tester.tap(find.byTooltip('Search wallets'));
    await tester.pump();
    await tester.pump(AppMotion.transition ~/ 2);
    final openingSearch = tester.getRect(searchSurface);
    expect(openingSearch.center.dx, bar.center.dx);
    expect(openingSearch.left, lessThan(compactSearch.left));
    expect(openingSearch.right, greaterThan(compactSearch.right));
    expect(openingSearch.width, lessThan(bar.width));
    await tester.pumpAndSettle();
    final expandedSearch = tester.getRect(searchSurface);
    expect(expandedSearch.left, bar.left);
    expect(expandedSearch.right, bar.right);
    expect(expandedSearch.bottom, bar.bottom);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(navigation('Wallet').hitTestable(), findsNothing);
    expect(
      tester.view.physicalSize.height / tester.view.devicePixelRatio -
          280 / tester.view.devicePixelRatio -
          tester.getRect(searchSurface).bottom,
      AppDimensions.space8,
    );
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getTopLeft(find.byType(WalletCarousel)) + const Offset(8, 8),
    );
    await tester.pump();
    await tester.pump(AppMotion.transition ~/ 2);
    final closingSearch = tester.getRect(searchSurface);
    expect(closingSearch.center.dx, bar.center.dx);
    expect(
      closingSearch.width,
      inExclusiveRange(compactSearch.width, bar.width),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(searchSurface), compactSearch);
    expect(
      find.descendant(of: search, matching: find.byType(TextField)),
      findsNothing,
    );
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      ModalRoute.of(tester.element(find.byType(WalletCarousel))),
      same(walletRoute),
    );
    expect(navigation('Wallet'), findsNothing);
    expect(history, findsNothing);
    expect(find.widgetWithText(AppBar, 'Wallet'), findsOneWidget);
    await tester.tap(pocketCard);
    await tester.pumpAndSettle();
    expect(find.byType(WalletCarousel), findsNothing);
    expect(tester.getRect(_navigationSurface), bar);
    expect(navigation('Wallet').hitTestable(), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    await tester.tap(switchWallet);
    await tester.pumpAndSettle();
    expect(find.byType(WalletCarousel), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byTooltip('Search wallets').hitTestable(), findsOneWidget);
    expect(navigation('Wallet'), findsNothing);
    await tester.tap(find.byTooltip('Close wallet chooser'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletCarousel), findsNothing);
    expect(navigation('Wallet').hitTestable(), findsOneWidget);
    await tester.tap(switchWallet);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search wallets'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Reserve');
    await tester.pumpAndSettle();
    expect(pocketCard, findsNothing);
    expect(find.widgetWithText(WalletCard, 'Reserve'), findsOneWidget);
    router.go('/home');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Search wallets'), findsNothing);
    expectSelectedTab('Overview');
    await tester.tap(navigation('Wallet').hitTestable());
    await tester.pumpAndSettle();
    expect(switchWallet.hitTestable(), findsOneWidget);

    final wallets = await tester.runAsync(() => db.select(db.wallets).get());
    expect(
      wallets!
          .singleWhere((wallet) => wallet.name == 'Reserve')
          .initialBalanceMinor,
      0,
    );
    expect(
      wallets
          .singleWhere((wallet) => wallet.name == 'Pocket cash')
          .initialBalanceMinor,
      2000,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'wallet chooser places a lifted wallet between visible neighbors and keeps a single pin',
    (tester) async {
      await initializeDateFormatting('en');
      await initializeDateFormatting('id_ID');
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late int cash;
      late int savings;
      await tester.runAsync(() async {
        cash = (await createCashWallet(db)).id;
        await db.walletsDao.addWallet(
          name: 'Bills',
          type: WalletType.bank,
          currency: 'IDR',
        );
        savings = await db.walletsDao.addWallet(
          name: 'Savings',
          type: WalletType.savings,
          currency: 'IDR',
          initialBalanceMinor: 3000,
        );
      });
      final preferences = _MemoryPreferences();
      ProviderContainer makeContainer() => ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(preferences),
        ],
      );
      final container = makeContainer();
      addTearDown(container.dispose);
      await tester.runAsync(
        () => container.read(appPreferencesProvider.notifier).load(),
      );
      router.go('/wallet');
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const MyApp()),
      );
      await tester.pumpAndSettle();

      final active = find.byType(WalletCard).hitTestable();
      final carousel = find.byType(WalletCarousel);
      final switchWallet = find.byTooltip('Switch wallet');
      final pin = find.byTooltip('Pin wallet');
      final unpin = find.byTooltip('Unpin wallet');
      String activeName() => tester.widget<WalletCard>(active).name;
      Finder card(String name) => find.descendant(
        of: carousel,
        matching: find.widgetWithText(WalletCard, name),
      );
      Finder nav(String label) => find.bySemanticsLabel(label).hitTestable();
      Future<Iterable<String>> walletOrder() async {
        final wallets = await tester.runAsync(
          () => db.walletsDao.watchWallets().first,
        );
        return wallets!.map((wallet) => wallet.name);
      }

      expect(activeName(), 'Cash');
      expect(pin, findsNothing);
      final add = find.byIcon(PhosphorIconsBold.plus).hitTestable();
      final navBounds = tester.getRect(_navigationSurface);
      final deckRect = tester.getRect(active);
      final movingCard = find.byKey(const ValueKey('moving-wallet-card'));
      void expectCardAt(Finder finder, Rect endpoint) {
        final bounds = tester.getRect(finder);
        expect((bounds.topLeft - endpoint.topLeft).distance, lessThan(0.25));
        expect(
          (bounds.bottomRight - endpoint.bottomRight).distance,
          lessThan(0.25),
        );
      }

      await tester.tap(switchWallet);
      await tester.pump();
      await tester.pump();
      expectCardAt(movingCard, deckRect);
      await tester.pump((AppMotion.emphasized + AppMotion.transition) ~/ 2);
      final moving = tester.getRect(movingCard);
      await tester.pumpAndSettle();
      final carouselRect = tester.getRect(card('Cash'));
      expect(moving.top, inExclusiveRange(deckRect.top, carouselRect.top));
      expect(
        moving.width,
        inExclusiveRange(carouselRect.width, deckRect.width),
      );
      expect(movingCard, findsNothing);
      final cancelOrder = find.widgetWithText(TextButton, 'Cancel');
      final saveOrder = find.widgetWithText(FilledButton, 'Save');
      expect(add, findsNothing);
      expect(saveOrder, findsNothing);
      expect(nav('Overview'), findsNothing);
      await tester.tap(pin);
      await tester.pumpAndSettle();
      expect(preferences.values[pinnedWalletKey], '$cash');
      await tester.tap(find.byTooltip('Previous wallet'));
      await tester.pumpAndSettle();

      final savingsCard = tester.getRect(card('Savings'));
      final billsPreview = tester.getRect(card('Bills'));
      final cashPreview = tester.getRect(card('Cash'));
      final previousCaret = tester.getCenter(find.byTooltip('Previous wallet'));
      final nextCaret = tester.getCenter(find.byTooltip('Next wallet'));
      await tester.drag(card('Savings'), const Offset(0, -110));
      await tester.pump();
      expectCardAt(card('Savings'), savingsCard);
      expectCardAt(card('Bills'), billsPreview);
      expectCardAt(card('Cash'), cashPreview);
      await tester.pump(AppMotion.emphasized ~/ 8);
      expect(
        tester.getCenter(card('Savings')).dy,
        lessThan(savingsCard.center.dy),
      );
      expectCardAt(card('Bills'), billsPreview);
      await tester.pump(AppMotion.emphasized * 0.375);
      final midLift = tester.getRect(card('Savings'));
      final midPreview = tester.getRect(card('Bills'));
      expect(tester.getRect(card('Cash')).width, lessThan(cashPreview.width));
      await tester.pumpAndSettle();
      final placementHint = find.text('Swipe down to confirm order');
      final placementMarker = find.descendant(
        of: carousel,
        matching: find.byIcon(PhosphorIconsRegular.arrowDown),
      );
      void expectPreviewNumber(String name, int number) {
        final preview = card(name);
        final label = find.descendant(
          of: preview,
          matching: find.text('$number'),
        );
        final balance = find.descendant(
          of: preview,
          matching: find.textContaining('Rp '),
        );
        final type = find
            .descendant(
              of: preview,
              matching: find.text(name == 'Bills' ? 'Bank account' : 'Cash'),
            )
            .last;
        final box = tester.renderObject<RenderBox>(preview);
        Offset centerInCard(Finder finder) {
          final child = tester.renderObject<RenderBox>(finder);
          return child.localToGlobal(
            child.size.center(Offset.zero),
            ancestor: box,
          );
        }

        final labelCenter = centerInCard(label);
        final balanceCenter = centerInCard(balance);
        expect(labelCenter.dx, greaterThan(balanceCenter.dx));
        expect(labelCenter.dy, closeTo(balanceCenter.dy, 0.25));
        expect(
          tester.widget<Text>(label).style?.fontSize,
          tester.widget<Text>(type).style?.fontSize,
        );
      }

      void expectNoNumber(int number) {
        expect(
          find.descendant(of: carousel, matching: find.text('$number')),
          findsNothing,
        );
      }

      expect(placementHint, findsOneWidget);
      expect(add, findsNothing);
      expect(find.byTooltip('Search wallets'), findsNothing);
      final cancelBounds = tester.getRect(cancelOrder);
      final saveBounds = tester.getRect(saveOrder);
      expect(cancelBounds.size, saveBounds.size);
      expect(saveBounds.height, AppDimensions.controlHeight);
      expect(saveBounds.left - cancelBounds.right, AppDimensions.space8);
      expect(cancelBounds.left, navBounds.left);
      expect(saveBounds.right, navBounds.right);
      expect(saveBounds.bottom, navBounds.bottom);
      final gap = tester.getCenter(placementMarker);
      final lifted = tester.getRect(card('Savings'));
      final liftedPreview = tester.getRect(card('Bills'));
      expect(
        midLift.center.dy,
        inExclusiveRange(lifted.center.dy, savingsCard.center.dy),
      );
      expect(lifted.width, closeTo(savingsCard.width, 1));
      expect(lifted.height, closeTo(savingsCard.height, 1));
      expect(
        midPreview.width,
        inExclusiveRange(liftedPreview.width, billsPreview.width),
      );
      expect(liftedPreview.center.dy, greaterThan(billsPreview.center.dy));
      expect(
        tester.getCenter(find.byTooltip('Previous position')),
        previousCaret,
      );
      expect(tester.getCenter(find.byTooltip('Next position')), nextCaret);
      final strip = tester.getRect(
        find.byKey(const ValueKey('wallet-reorder-position')),
      );
      expect(strip.top - lifted.bottom, closeTo(AppDimensions.space8, 1));
      expect(strip.center.dx, closeTo(lifted.center.dx, 1));
      final previewBox = tester.renderObject<RenderBox>(card('Bills'));
      for (final corner in [
        Offset.zero,
        previewBox.size.topRight(Offset.zero),
        previewBox.size.bottomLeft(Offset.zero),
        previewBox.size.bottomRight(Offset.zero),
      ]) {
        expect(strip.contains(previewBox.localToGlobal(corner)), isTrue);
      }
      expect(tester.getCenter(card('Bills')).dx, lessThan(gap.dx));
      expect(tester.getCenter(card('Cash')).dx, greaterThan(gap.dx));
      expectPreviewNumber('Bills', 2);
      expectNoNumber(3);
      expectPreviewNumber('Cash', 1);
      expect(await walletOrder(), ['Cash', 'Bills', 'Savings']);

      await tester.tap(card('Cash'));
      await tester.pumpAndSettle();
      expectNoNumber(1);
      expectPreviewNumber('Bills', 3);
      expectPreviewNumber('Cash', 2);
      expect(tester.getCenter(card('Cash')).dx, greaterThan(gap.dx));
      await tester.tap(card('Cash'));
      await tester.pumpAndSettle();
      expectPreviewNumber('Cash', 1);
      expectNoNumber(2);
      expectPreviewNumber('Bills', 3);
      await tester.tap(find.byTooltip('Previous position'));
      await tester.pumpAndSettle();
      expectNoNumber(1);
      await tester.tap(find.byTooltip('Previous position'));
      await tester.pumpAndSettle();
      expectNoNumber(3);
      await tester.tap(find.byTooltip('Next position'));
      await tester.pumpAndSettle();
      expectNoNumber(1);
      await tester.flingFrom(gap, const Offset(140, 0), 800);
      await tester.pumpAndSettle();
      expectNoNumber(3);
      expect(await walletOrder(), ['Cash', 'Bills', 'Savings']);

      await tester.flingFrom(gap, const Offset(140, 0), 800);
      await tester.pumpAndSettle();
      expectNoNumber(2);
      expect(tester.getCenter(placementMarker), gap);
      expect(tester.getCenter(card('Savings')).dy, lessThan(gap.dy));
      expect(tester.getCenter(card('Cash')).dx, lessThan(gap.dx));
      expect(tester.getCenter(card('Bills')).dx, greaterThan(gap.dx));
      final placementGap =
          tester.getRect(card('Bills')).left -
          tester.getRect(card('Cash')).right;
      expect(placementGap, greaterThanOrEqualTo(AppDimensions.touchTarget));
      expect(await walletOrder(), ['Cash', 'Bills', 'Savings']);

      await tester.drag(card('Savings'), const Offset(0, 110));
      await tester.pumpAndSettle();
      expect(placementHint, findsNothing);
      for (final number in [1, 2, 3]) {
        expectNoNumber(number);
      }
      expect(await walletOrder(), ['Cash', 'Savings', 'Bills']);

      await tester.drag(card('Savings'), const Offset(0, -110));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous position'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(card('Cash')).dx, greaterThan(gap.dx));
      await tester.tap(cancelOrder);
      await tester.pumpAndSettle();
      expect(carousel, findsOneWidget);
      expect(await walletOrder(), ['Cash', 'Savings', 'Bills']);

      await tester.drag(card('Savings'), const Offset(0, -110));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous position'));
      await tester.pumpAndSettle();
      final beforeReturn = tester.getRect(card('Savings'));
      final smallCash = tester.getRect(card('Cash'));
      await tester.tap(saveOrder);
      await tester.pump();
      expect(find.byType(PageView), findsOneWidget);
      expectCardAt(card('Savings'), beforeReturn);
      await tester.pump(AppMotion.emphasized ~/ 2);
      final midReturn = tester.getRect(card('Savings'));
      final midCash = tester.getRect(card('Cash'));
      expect(find.byType(PageView), findsOneWidget);
      await tester.pumpAndSettle();
      final returned = tester.getRect(card('Savings'));
      expect(
        midReturn.center.dy,
        inExclusiveRange(beforeReturn.center.dy, returned.center.dy),
      );
      expect(
        midCash.width,
        inExclusiveRange(smallCash.width, tester.getRect(card('Cash')).width),
      );
      expect(returned.center.dy, closeTo(savingsCard.center.dy, 1));
      expect(find.byType(PageView), findsNothing);
      expect(placementHint, findsNothing);
      expect(await walletOrder(), ['Savings', 'Cash', 'Bills']);
      expect(
        tester.getCenter(card('Savings')).dx,
        closeTo(tester.getCenter(carousel).dx, 1),
      );
      expect(
        tester.getCenter(pin).dx,
        greaterThan(tester.getCenter(find.text('Rp 3.000')).dx),
      );
      await tester.tap(pin);
      await tester.pumpAndSettle();
      expect(unpin, findsOneWidget);
      expect(preferences.values[pinnedWalletKey], '$savings');
      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      expect(pin, findsOneWidget);
      expect(unpin, findsNothing);
      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      final billsInCarousel = tester.getRect(card('Bills'));
      await tester.tap(card('Bills'));
      await tester.pump();
      await tester.pump();
      expectCardAt(movingCard, billsInCarousel);
      await tester.pump((AppMotion.emphasized + AppMotion.transition) ~/ 2);
      final returning = tester.getRect(movingCard);
      await tester.pumpAndSettle();
      expect(activeName(), 'Bills');
      final billsInDeck = tester.getRect(active);
      expect(
        returning.top,
        inExclusiveRange(billsInDeck.top, billsInCarousel.top),
      );
      expect(
        returning.width,
        inExclusiveRange(billsInCarousel.width, billsInDeck.width),
      );
      expect(movingCard, findsNothing);
      expect(pin, findsNothing);
      expect(unpin, findsNothing);

      await tester.tap(nav('Overview'));
      await tester.pumpAndSettle();
      await tester.tap(nav('Wallet'));
      await tester.pumpAndSettle();
      expect(activeName(), 'Bills');
      await tester.tap(nav('More'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('App settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open Wallet tab with'));
      await tester.tap(find.text('Open Wallet tab with'));
      await tester.pumpAndSettle();
      final pinnedOption = find.text('Pinned wallet');
      await tester.ensureVisible(pinnedOption);
      await tester.tap(pinnedOption);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.tap(nav('Wallet'));
      await tester.pumpAndSettle();
      expect(activeName(), 'Savings');

      await tester.tap(switchWallet);
      await tester.pumpAndSettle();
      expect(carousel, findsOneWidget);
      await tester.tap(find.byTooltip('Next wallet'));
      await tester.pumpAndSettle();
      await tester.tap(card('Cash'));
      await tester.pumpAndSettle();
      expect(activeName(), 'Cash');
      await tester.tap(nav('Overview'));
      await tester.pumpAndSettle();
      await tester.tap(nav('Wallet'));
      await tester.pumpAndSettle();
      expect(activeName(), 'Savings');

      final restarted = makeContainer();
      addTearDown(restarted.dispose);
      await restarted.read(appPreferencesProvider.notifier).load();
      expect(
        restarted.read(walletOpeningModeProvider),
        WalletOpeningMode.pinned,
      );
      expect(restarted.read(settingProvider(lastWalletKey)), '$cash');
      expect(restarted.read(settingProvider(pinnedWalletKey)), '$savings');
      await tester.runAsync(() => db.walletsDao.setArchived(savings, true));
      await tester.pumpAndSettle();
      expect(activeName(), 'Cash');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'header opens notifications and More opens profile and theme settings',
    (tester) async {
      await initializeDateFormatting('en');
      await initializeDateFormatting('id_ID');
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      const appearance = MethodChannel('com.andrew.uangku/appearance');
      final nativeThemes = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(appearance, (call) async {
        if (call.method == 'setTheme') {
          nativeThemes.add(call.arguments as String);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(appearance, null));
      PackageInfo.setMockInitialValues(
        appName: 'UangKu',
        packageName: 'test.uangku',
        version: '1.2.3',
        buildNumber: '2004', // ARM64 split, build 4.
        buildSignature: '',
      );
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => createCashWallet(db));
      final manifest = (await tester.runAsync(
        () => AssetManifest.loadFromAssetBundle(rootBundle),
      ))!;
      expect(
        manifest.listAssets().where(
          (path) => path.startsWith('assets/avatars/'),
        ),
        unorderedEquals(
          ProfilePortrait.values.map((portrait) => portrait.assetPath),
        ),
      );
      final preferences = _MemoryPreferences()
        ..values[profileAvatarKey] = 'coralHijab';
      ProviderContainer makeContainer() => ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(preferences),
          activeNotificationsProvider.overrideWith(
            (ref) async => const [
              ActiveNotification(
                title: 'Card reminder',
                body: 'Payment due soon',
              ),
            ],
          ),
          pendingNotificationsProvider.overrideWith((_) async => const []),
        ],
      );
      final container = makeContainer();
      addTearDown(container.dispose);
      await tester.runAsync(
        () => container.read(appPreferencesProvider.notifier).load(),
      );
      router.go('/home');
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const MyApp()),
      );
      await tester.pumpAndSettle();

      final greeting = find.textContaining(
        RegExp(r'^Good (morning|afternoon|evening)$'),
      );
      final avatar = find.descendant(
        of: find.byType(ProfileAvatar),
        matching: find.byType(PortraitAvatar),
      );
      Color avatarBackground() => tester
          .widget<ColoredBox>(
            find
                .descendant(of: avatar, matching: find.byType(ColoredBox))
                .first,
          )
          .color;
      expect(greeting, findsOneWidget);
      expect(
        tester.widget<PortraitAvatar>(avatar).portrait,
        ProfilePortrait.bear,
      );
      expect(avatarBackground(), AppTheme.light.colorScheme.primaryContainer);
      Finder nav(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.button == true &&
            widget.properties.label == label,
      );
      Future<void> checkDockScrolling({required bool hides}) async {
        tester.view.physicalSize = const Size(360, 520);
        await tester.pumpAndSettle();
        final dock = nav('More').hitTestable();
        expect(dock, findsOneWidget);
        final bounds = tester.getRect(_navigationSurface.first);
        expect(bounds.width, lessThan(360));
        expect(bounds.bottom, lessThan(520));
        await tester.dragFrom(const Offset(180, 380), const Offset(0, -160));
        await tester.pumpAndSettle();
        expect(dock, hides ? findsNothing : findsOneWidget);
        await tester.dragFrom(const Offset(180, 130), const Offset(0, 280));
        await tester.pumpAndSettle();
        expect(dock, findsOneWidget);
        tester.view.physicalSize = const Size(360, 740);
        await tester.pumpAndSettle();
      }

      await checkDockScrolling(hides: true);
      await tester.tap(nav('More'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('App settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App settings'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
      expect(
        container.read(navigationLayoutProvider),
        NavigationLayout.centered,
      );
      expect(
        container.read(navigationVisibilityProvider),
        NavigationVisibility.hideOnScroll,
      );
      await tester.tap(find.text('Navigation bar'));
      await tester.pumpAndSettle();
      expect(find.text('Full width'), findsNothing);
      expect(find.text('Floating dock'), findsNothing);
      expect(find.byIcon(PhosphorIconsFill.checkCircle), findsNothing);
      await tester.tap(find.text('Always visible'));
      await tester.pumpAndSettle();
      expect(
        container.read(navigationVisibilityProvider),
        NavigationVisibility.alwaysVisible,
      );
      await tester.tap(find.text('Add button'));
      await tester.pumpAndSettle();
      Finder inSheet(Finder matching) =>
          find.descendant(of: find.byType(BottomSheet), matching: matching);
      expect(inSheet(find.byType(MainNavigationBar)), findsNothing);
      expect(
        inSheet(find.byIcon(PhosphorIconsRegular.plusCircle)),
        findsNothing,
      );
      expect(inSheet(find.text('FAB in center')), findsOneWidget);
      await tester.tap(inSheet(find.text('FAB on right')));
      await tester.pumpAndSettle();
      expect(
        container.read(navigationLayoutProvider),
        NavigationLayout.separate,
      );
      expect(find.text('24-hour'), findsOneWidget);
      await tester.tap(find.text('Time format'));
      await tester.pumpAndSettle();
      expect(find.text('14:30'), findsOneWidget);
      expect(find.text('2:30 PM'), findsOneWidget);
      await tester.tap(find.text('12-hour'));
      await tester.pumpAndSettle();
      expect(find.text('12-hour'), findsOneWidget);
      expect(container.read(timeFormatProvider), AppTimeFormat.hour12);
      expect(
        MediaQuery.alwaysUse24HourFormatOf(
          tester.element(find.text('Time format')),
        ),
        isFalse,
      );

      expect(find.text('Startup animation'), findsNothing);

      await tester.tap(find.text('Change name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ayu');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Ayu'), findsOneWidget);

      for (final (label, value, style) in [
        ('Light', 'light', null),
        ('Glass Dark', 'glassDark', GlassStyle.dark),
        ('Dark', 'dark', null),
      ]) {
        await tester.tap(find.text('Theme'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text('Glass Light'), findsNothing);
        expect(find.byIcon(PhosphorIconsFill.checkCircle), findsNothing);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(preferences.values[appThemeModeKey], value);
        expect(find.text(label), findsOneWidget);
        final theme = Theme.of(tester.element(find.byType(AppBar)));
        expect(theme.extension<GlassStyle>(), style);
      }
      expect(nativeThemes, ['system', 'light', 'dark']);
      expect(
        Theme.of(tester.element(find.byType(AppBar))).brightness,
        Brightness.dark,
      );
      expect(avatarBackground(), AppTheme.dark.colorScheme.primaryContainer);
      await tester.tap(find.text('Change avatar'));
      await tester.pumpAndSettle();
      final picker = find.byType(BottomSheet);
      Finder avatarChoice(String label) => find.descendant(
        of: picker,
        matching: find.bySemanticsLabel('$label avatar'),
      );
      expect(
        find.descendant(of: picker, matching: find.byType(PortraitAvatar)),
        findsNWidgets(ProfilePortrait.values.length),
      );
      expect(find.text('Cat'), findsNothing);
      expect(find.text('Gold headband'), findsNothing);
      expect(avatarChoice('Gold headband'), findsOneWidget);
      expect(avatarChoice('Coral hijab'), findsNothing);
      expect(avatarChoice('Teal hoodie'), findsOneWidget);
      expect(avatarChoice('Braids'), findsOneWidget);
      await tester.tap(avatarChoice('Cat'));
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
      expect(
        tester.widget<PortraitAvatar>(avatar).portrait,
        ProfilePortrait.cat,
      );
      expect(preferences.values[profileAvatarKey], 'cat');

      await tester.tap(find.text('Change avatar'));
      await tester.pumpAndSettle();
      final silverHair = avatarChoice('Silver hair');
      await tester.ensureVisible(silverHair);
      await tester.pumpAndSettle();
      await tester.tap(silverHair);
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
      expect(
        tester.widget<PortraitAvatar>(avatar).portrait,
        ProfilePortrait.silverHair,
      );
      expect(avatarBackground(), AppTheme.dark.colorScheme.primaryContainer);

      expect(preferences.values[profileNameKey], 'Ayu');
      expect(preferences.values[appThemeModeKey], 'dark');
      expect(preferences.values[profileAvatarKey], 'silverHair');
      final limit = find.text('Max photos per transaction');
      expect(container.read(transactionPhotoLimitProvider), 5);
      await tester.ensureVisible(limit);
      await tester.pumpAndSettle();
      await tester.tap(limit);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('3')),
      );
      await tester.pumpAndSettle();
      expect(container.read(transactionPhotoLimitProvider), 3);
      expect(preferences.values[transactionPhotoLimitKey], '3');
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      final version = find.text('Version 1.2.3 build 4');
      expect(version.hitTestable(), findsOneWidget);
      expect(tester.widget<Text>(version).textAlign, TextAlign.center);
      expect(find.text('About'), findsNothing);
      expect(find.text('App version'), findsNothing);
      expect(
        find.ancestor(of: version, matching: find.byType(ListTile)),
        findsNothing,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      final addAction = nav('Add transaction');
      expect(
        tester.getTopLeft(addAction).dx,
        greaterThan(tester.getTopRight(nav('More')).dx),
      );
      await tester.longPress(addAction);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(TransactionPage), findsNothing);
      await tester.tap(addAction);
      await tester.pumpAndSettle();
      expect(find.byType(TransactionPage), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(tester.widget<Semantics>(nav('More')).properties.selected, isTrue);
      await tester.tap(nav('Overview'));
      await tester.pumpAndSettle();
      await checkDockScrolling(hides: false);
      expect(greeting, findsOneWidget);
      expect(find.text('Ayu'), findsOneWidget);
      expect(
        tester.widget<PortraitAvatar>(avatar).portrait,
        ProfilePortrait.silverHair,
      );

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Notifications'), findsOneWidget);
      expect(find.text('Card reminder'), findsOneWidget);
      expect(find.text('Payment due soon'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final restarted = makeContainer();
      addTearDown(restarted.dispose);
      await restarted.read(appPreferencesProvider.notifier).load();
      expect(restarted.read(timeFormatProvider), AppTimeFormat.hour12);
      expect(restarted.read(transactionPhotoLimitProvider), 3);
      expect(
        restarted.read(navigationVisibilityProvider),
        NavigationVisibility.alwaysVisible,
      );
      expect(
        restarted.read(navigationLayoutProvider),
        NavigationLayout.separate,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: restarted, child: const MyApp()),
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ayu'), findsOneWidget);
      expect(
        tester.widget<PortraitAvatar>(avatar).portrait,
        ProfilePortrait.silverHair,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('transaction actions scroll with the form during entry', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => createCashWallet(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => TransactionPage.open(context),
                child: const Text('New transaction'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final openTransaction = find.widgetWithText(TextButton, 'New transaction');
    await tester.tap(openTransaction);
    await tester.pumpAndSettle();
    final add = find.byTooltip('Add description');
    final actionSurface = find.ancestor(
      of: add,
      matching: find.byType(FormFieldSurface),
    );
    expect(actionSurface, findsNothing);
    expect(tester.getSize(add), const Size.square(AppDimensions.touchTarget));
    final save = find.widgetWithText(FilledButton, 'Save');
    final keypad = find.byType(NumberPad);
    final titleField = find.descendant(
      of: find.byKey(const ValueKey('note')),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(titleField).decoration!.hintText,
      'e.g. Groceries',
    );
    for (final label in ['Category *', 'Wallet *', 'Date and time *']) {
      expect(find.widgetWithText(FormFieldHeader, label), findsOneWidget);
    }
    expect(find.textContaining('(optional)'), findsNothing);
    expect(
      tester.getBottomLeft(find.text('Title')).dy,
      lessThan(tester.getTopLeft(titleField).dy),
    );
    final tabs = find.byKey(const ValueKey('transaction-tabs'));
    final wallet = find.byKey(const ValueKey('from-wallet'));
    final date = find.byKey(const ValueKey('date'));
    expect(
      tester.getRect(date).top - tester.getRect(wallet).bottom,
      AppDimensions.space16,
    );
    final categoryPicker = find.widgetWithText(FormPickerField, 'Category *');
    final datePickers = find.descendant(
      of: date,
      matching: find.byType(FormPickerButton),
    );
    expect(datePickers, findsNWidgets(2));
    for (final (picker, glyph) in [
      (categoryPicker, PhosphorIconsBold.tag),
      (wallet, PhosphorIconsBold.wallet),
      (datePickers.first, PhosphorIconsBold.calendarBlank),
      (datePickers.last, PhosphorIconsBold.clock),
    ]) {
      final button = find.descendant(
        of: picker,
        matching: find.byType(TextButton),
      );
      final bounds = tester.getRect(button);
      expect(bounds.height, AppDimensions.controlHeight);
      final icon = find.descendant(of: button, matching: find.byIcon(glyph));
      expect(tester.getSize(icon), const Size.square(AppDimensions.iconSize));
      expect(
        IconTheme.of(tester.element(icon)).color,
        AppTheme.dark.colorScheme.onSurface,
      );
      final caret = find.descendant(
        of: button,
        matching: find.byIcon(PhosphorIconsBold.caretDown),
      );
      if (glyph == PhosphorIconsBold.clock) {
        expect(caret, findsNothing);
      } else {
        expect(tester.getRect(icon).left - bounds.left, AppDimensions.space16);
        expect(
          bounds.right - tester.getRect(caret).right,
          AppDimensions.space16,
        );
        expect(
          tester.getSize(caret),
          const Size.square(AppDimensions.iconSize),
        );
        expect(
          IconTheme.of(tester.element(caret)).color,
          AppTheme.dark.colorScheme.onSurface,
        );
      }
    }
    for (final control in [tabs, titleField, wallet, date, save]) {
      final bounds = tester.getRect(control);
      expect(bounds.left, 16);
      expect(bounds.right, 344);
    }
    final titleBounds = tester.getRect(titleField);
    await tester.tap(find.widgetWithText(TextButton, 'Income'));
    await tester.pump();
    expect(tester.getRect(titleField).left, greaterThan(titleBounds.left));
    await tester.pumpAndSettle();
    expect(tester.getRect(titleField), titleBounds);
    expect(
      tester.widget<TextField>(titleField).decoration!.hintText,
      'e.g. Salary',
    );
    expect(keypad, findsNothing);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    // Also check the footer alignment when the whole form fits.
    const screenHeight = 800.0;
    tester.view.physicalSize = const Size(360, screenHeight);
    await tester.pumpAndSettle();
    final restingSave = tester.getRect(save);
    final restingAdd = tester.getRect(add);
    expect(restingSave.bottom, screenHeight - AppDimensions.space8);
    final zeroAmount = find.text('Rp 0');
    final heading = find.text('Amount (IDR) *');
    final box = tester.getRect(find.byType(NumberInputBox));
    expect(tester.getTopLeft(heading).dx, box.left);
    expect(tester.getTopLeft(zeroAmount).dx, box.left + AppDimensions.space16);
    expect(
      tester.getTopLeft(zeroAmount).dy,
      greaterThan(tester.getBottomLeft(heading).dy),
    );
    await tester.tap(zeroAmount);
    await tester.pumpAndSettle();
    expect(find.byIcon(PhosphorIconsBold.backspace), findsOneWidget);
    for (final element in find.byType(Icon).evaluate()) {
      final icon = element.widget as Icon;
      expect(icon.icon?.fontPackage, 'phosphoricons_flutter');
      expect(
        icon.size ?? IconTheme.of(element).size,
        AppDimensions.iconSize,
        reason: '${icon.icon} should use the shared icon size',
      );
    }
    final keypadBounds = tester.getRect(keypad);
    expect(keypadBounds.bottom, screenHeight - AppDimensions.space8);
    final firstKey = find.widgetWithText(TextButton, '1');
    final comma = find.widgetWithText(TextButton, ',');
    expect(tester.widget<TextButton>(comma).onPressed, isNull);
    expect(tester.getCenter(comma).dx, tester.getCenter(find.text('9')).dx);
    expect(
      tester.getCenter(find.text('000')).dx,
      tester.getCenter(firstKey).dx,
    );
    expect(find.text('00'), findsNothing);
    expect(keypadBounds.left, AppDimensions.space8);
    expect(keypadBounds.right, 360 - AppDimensions.space8);
    expect(tester.getTopLeft(firstKey).dx, AppDimensions.space16);
    expect(tester.getSize(firstKey).height, AppDimensions.controlHeight);
    final secondKey = find.widgetWithText(TextButton, '2');
    final fourthKey = find.widgetWithText(TextButton, '4');
    expect(
      tester.getTopLeft(secondKey).dx - tester.getTopRight(firstKey).dx,
      AppDimensions.space8,
    );
    expect(
      tester.getTopLeft(fourthKey).dy - tester.getBottomLeft(firstKey).dy,
      AppDimensions.space8,
    );
    expect(tester.getBottomLeft(add).dy, lessThan(tester.getTopLeft(save).dy));
    expect(tester.getRect(save), restingSave);
    expect(tester.getRect(add), restingAdd);
    expect(save.hitTestable(), findsNothing);
    expect(add.hitTestable(), findsNothing);
    Finder keypadButton(String tooltip) => find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
    );
    final showOperations = keypadButton('Show calculator operations');
    final hideOperations = keypadButton('Hide calculator operations');
    final backspace = keypadButton('Backspace');
    final hideKeypad = keypadButton('Hide keypad');
    final plus = find.widgetWithText(TextButton, '+');
    expect(plus, findsNothing);
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    final toggleElement = tester.element(showOperations);
    final backspaceElement = tester.element(backspace);
    final hideKeypadElement = tester.element(hideKeypad);
    final digitBounds = tester.getRect(firstKey);
    await tester.tap(showOperations);
    await tester.pumpAndSettle();
    expect(hideOperations.hitTestable(), findsOneWidget);
    expect(tester.getRect(firstKey), digitBounds);
    expect(tester.element(hideOperations), same(toggleElement));
    expect(tester.element(backspace), same(backspaceElement));
    expect(tester.element(hideKeypad), same(hideKeypadElement));
    expect(
      tester.getBottomLeft(plus).dy,
      lessThan(tester.getTopLeft(firstKey).dy),
    );
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 7'), findsOneWidget);
    expect(keypad, findsOneWidget);
    expect(save.hitTestable(), findsNothing);
    await tester.tap(hideOperations);
    await tester.pumpAndSettle();
    expect(plus, findsNothing);
    expect(showOperations.hitTestable(), findsOneWidget);
    expect(tester.element(showOperations), same(toggleElement));
    expect(tester.element(backspace), same(backspaceElement));
    expect(tester.element(hideKeypad), same(hideKeypadElement));
    expect(find.text('Rp 7'), findsOneWidget);
    await tester.tap(titleField);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 120);
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getSize(firstKey), digitBounds.size);
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    expect(tester.testTextInput.isVisible, isTrue);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    tester.view.viewInsets = const FakeViewPadding(bottom: 314);
    await tester.pumpAndSettle();
    expect(tester.getRect(save), restingSave.translate(0, -24));
    expect(tester.getRect(add), restingAdd.translate(0, -24));
    expect(save.hitTestable(), findsNothing);
    final viewport = find.ancestor(
      of: save,
      matching: find.byType(SingleChildScrollView),
    );
    final typingBounds = tester.getRect(viewport);
    await tester.tap(find.text('Rp 7'));
    await tester.pump();
    expect(tester.getTopLeft(keypad).dy, screenHeight - 314);
    tester.view.viewInsets = const FakeViewPadding(bottom: 120);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getRect(viewport), typingBounds);
    expect(tester.getTopLeft(keypad).dy, screenHeight - 314);
    expect(tester.getBottomLeft(keypad).dy, screenHeight - 24 - 8);
    expect(tester.getSize(firstKey).height, 60.5);
    tester.view.resetViewInsets();
    tester.view.padding = const FakeViewPadding(bottom: 24);
    await tester.pumpAndSettle();
    expect(tester.getRect(viewport), typingBounds);
    expect(tester.getTopLeft(keypad).dy, screenHeight - 314);
    expect(keypad, findsOneWidget);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(keypad, findsOneWidget);
    expect(save.hitTestable(), findsOneWidget);
    expect(add.hitTestable(), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(keypad, findsNothing);
    expect(add, findsNothing);
    final field = find.descendant(
      of: find.byKey(const ValueKey('description')),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Test note');
    final remove = find.byTooltip('Remove description');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    final addRepeat = find.byTooltip('Add repeat');
    final removeRepeat = find.byTooltip('Remove repeat');
    await tester.tap(addRepeat);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Weekly'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Increase repeat interval'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Repeats every 2 weeks'), findsOneWidget);

    final endDate = find.descendant(
      of: find.byKey(const ValueKey('repeat-end')),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(endDate);
    expect(
      tester.widget<TextField>(endDate).enableInteractiveSelection,
      isFalse,
    );
    final restingDateWidth = tester.getRect(endDate).width;
    final hold = await tester.startGesture(tester.getCenter(endDate));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.getRect(endDate).width,
      closeTo(restingDateWidth * 0.96, 0.01),
    );
    await hold.cancel();
    await tester.pumpAndSettle();
    await tester.tap(endDate);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(PhosphorIconsBold.caretRight));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('1')),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(endDate).controller!.text, isNotEmpty);

    await tester.ensureVisible(removeRepeat);
    await tester.tap(removeRepeat);
    await tester.pumpAndSettle();
    expect(addRepeat, findsOneWidget);
    expect(endDate, findsNothing);

    final category = find.text('Choose a category');
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salary'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(wallet);
    await tester.tap(wallet);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionPage), findsNothing);
    expect(openTransaction, findsOneWidget);
    final saved = await tester.runAsync(
      () => db.select(db.transactions).getSingle(),
    );
    expect(saved?.type, TxType.income);
    expect(saved?.amountMinor, 7);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets(
    'Quick Add opens categories and budgets separately and carries the new category into its budget',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => createCashWallet(db));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MyApp(),
        ),
      );
      await tester.pumpAndSettle();

      QuickAddSheet.show(tester.element(find.byType(FloatingBottomBar)));
      await tester.pumpAndSettle();
      expect(find.text('Add Category'), findsOneWidget);
      expect(find.text('Set New Budget'), findsOneWidget);
      await tester.tap(find.text('Add Category'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Parking');
      await tester.pumpAndSettle();
      expect(find.text('Suggested categories'), findsNothing);
      final budgetToggle = find.widgetWithText(SwitchListTile, 'Set a budget');
      final saveCategory = find.widgetWithText(FilledButton, 'Save Category');
      expect(
        find.ancestor(
          of: budgetToggle,
          matching: find.byType(FormFieldSurface),
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(budgetToggle).dy,
        lessThan(tester.getTopLeft(saveCategory).dy),
      );
      await tester.tap(find.text('Set a budget'));
      await tester.pump();
      await tester.tap(find.text('Continue to budget'));
      await tester.pumpAndSettle();
      final parkingPicker = find.widgetWithText(CategoryPickerField, 'Parking');
      expect(parkingPicker, findsOneWidget);
      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      expect(parkingPicker, findsNothing);
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      expect(parkingPicker, findsOneWidget);
      final saveBudget = find.widgetWithText(FilledButton, 'Save budget');
      expect(
        tester.getBottomLeft(find.byTooltip('Add budget name')).dy,
        lessThan(tester.getTopLeft(saveBudget).dy),
      );
      final spending = find.text('Spending limit (IDR) *');
      final keypad = find.byType(NumberPad);
      Future<void> enterSpending(
        List<String> keys, {
        bool clear = false,
      }) async {
        await tester.tap(spending);
        await tester.pumpAndSettle();
        if (clear) {
          await tester.tap(find.byTooltip('Clear amount'));
          await tester.pumpAndSettle();
        }
        for (final key in keys) {
          await tester.tap(
            find.descendant(of: keypad, matching: find.text(key)),
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Hide keypad'));
        await tester.pumpAndSettle();
      }

      await enterSpending(['1', '0', '0', '000']);
      await tester.ensureVisible(saveBudget);
      await tester.tap(saveBudget);
      await tester.pumpAndSettle();

      expect(find.text('New budget'), findsOneWidget);
      await tester.tap(find.text('Rp 0 of Rp 100.000'));
      await tester.pumpAndSettle();
      expect(find.text('Edit budget'), findsOneWidget);
      expect(parkingPicker, findsOneWidget);
      await enterSpending(['1', '5', '0', '000'], clear: true);
      await tester.ensureVisible(saveBudget);
      await tester.tap(saveBudget);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Budgets'));
      await tester.pumpAndSettle();
      expect(find.text('New budget'), findsOneWidget);
      expect(find.text('Rp 0 of Rp 150.000'), findsOneWidget);
      expect(find.text('Rp 0 of Rp 100.000'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'the budget picker shares spending across selected wallets in one currency',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => createCashWallet(db));
      final euroWallet = await tester.runAsync(
        () => db.walletsDao.addWallet(
          name: 'Euro wallet',
          type: WalletType.cash,
          currency: 'EUR',
        ),
      );
      final secondEuroWallet = await tester.runAsync(
        () => db.walletsDao.addWallet(
          name: 'Travel wallet',
          type: WalletType.cash,
          currency: 'EUR',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            settingProvider(defaultCurrencyKey).overrideWithValue('USD'),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const TargetPage()),
        ),
      );
      await tester.pumpAndSettle();
      final pillTabs = find.byWidgetPredicate(
        (widget) =>
            widget is FormTypeTabs &&
            widget.appearance == FormTypeTabsAppearance.pill,
      );
      expect(pillTabs, findsOneWidget);
      await tester.tap(find.text('New budget'));
      await tester.pumpAndSettle();
      expect(pillTabs, findsNWidgets(2));
      final amount = find.byType(NumberInputBox);
      final save = find.widgetWithText(FilledButton, 'Save budget');
      final keypad = find.byType(NumberPad);
      final wallet = find.widgetWithText(FormPickerField, 'Wallets *');
      final cash = find.widgetWithText(WalletPickerRow, 'Cash');
      final euro = find.widgetWithText(WalletPickerRow, 'Euro wallet');
      final travel = find.widgetWithText(WalletPickerRow, 'Travel wallet');
      final unchecked = find.byIcon(PhosphorIconsRegular.circle);
      final checked = find.byIcon(PhosphorIconsFill.checkCircle);
      final apply = find.widgetWithText(FilledButton, 'Apply');
      final periodLabel = find.widgetWithText(
        FormFieldHeader,
        'Budget period *',
      );
      final period = find.byType(FormTypeTabs<BudgetPeriod>);
      expect(find.text('All expenses in the selected wallets'), findsOneWidget);
      expect(
        find.widgetWithText(NumberInputBox, 'Spending limit *'),
        findsOneWidget,
      );
      expect(find.byType(CategoryPickerField), findsNothing);
      expect(tester.getRect(amount).left, AppDimensions.space16);
      expect(tester.getRect(wallet).left, AppDimensions.space16);
      expect(
        tester.getTopLeft(periodLabel).dy - tester.getBottomLeft(wallet).dy,
        AppDimensions.space16,
      );
      await tester.tap(wallet);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(BottomSheet, 'Choose wallets'),
        findsOneWidget,
      );
      expect(euro, findsOneWidget);
      expect(travel, findsOneWidget);
      for (final row in [cash, euro, travel]) {
        expect(find.descendant(of: row, matching: unchecked), findsOneWidget);
      }
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.tap(cash);
      await tester.pumpAndSettle();
      expect(find.descendant(of: cash, matching: checked), findsOneWidget);
      expect(euro, findsNothing);
      expect(travel, findsNothing);
      await tester.tap(cash);
      await tester.pumpAndSettle();
      expect(euro, findsOneWidget);
      expect(travel, findsOneWidget);
      await tester.tap(euro);
      await tester.pumpAndSettle();
      expect(cash, findsNothing);
      final search = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'travel');
      await tester.pumpAndSettle();
      expect(euro, findsNothing);
      expect(travel, findsOneWidget);
      await tester.tap(travel);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: euro, matching: checked), findsOneWidget);
      expect(find.descendant(of: travel, matching: checked), findsOneWidget);
      await tester.tap(euro);
      await tester.pumpAndSettle();
      expect(cash, findsNothing);
      await tester.tap(euro);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: period, matching: find.text('Weekly')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FormTypeTabs<BudgetPeriod>>(period).selected,
        BudgetPeriod.weekly,
      );
      await tester.tap(find.text('Spending limit (EUR) *'));
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsNothing);
      for (final key in ['1', '2', ',', '5', '0']) {
        await tester.tap(find.descendant(of: keypad, matching: find.text(key)));
        await tester.pumpAndSettle();
      }
      expect(find.text('€ 12,50'), findsOneWidget);
      await tester.tap(find.byTooltip('Hide keypad'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(find.text('Choose a category'));
      await tester.pumpAndSettle();
      expect(find.text('All expenses'), findsNothing);
      await tester.tap(find.byTooltip('Add category'));
      await tester.pumpAndSettle();
      expect(find.text('Set a budget'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food & Drink'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(CategoryPickerField, 'Food & Drink'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryPickerField), findsNothing);
      await tester.tap(save);
      await tester.pumpAndSettle();
      final budget = await tester.runAsync(
        () => db.select(db.budgets).getSingle(),
      );
      expect(budget!.currency, 'EUR');
      expect(budget.categoryId, isNull);
      expect(budget.period, BudgetPeriod.weekly);
      expect(budget.amountMinor, 1250);

      expect(find.text('2 wallets · EUR'), findsOneWidget);
      await tester.tap(find.text('2 wallets · EUR'));
      await tester.pumpAndSettle();
      await tester.tap(wallet);
      await tester.pumpAndSettle();
      expect(find.descendant(of: euro, matching: checked), findsOneWidget);
      expect(find.descendant(of: travel, matching: checked), findsOneWidget);
      expect(cash, findsNothing);
      await tester.tap(travel);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(wallet);
      await tester.pumpAndSettle();
      expect(find.descendant(of: travel, matching: checked), findsOneWidget);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final shared = await tester.runAsync(
        () => db.budgetsDao.getBudgetWithWallets(budget.id),
      );
      expect(
        shared!.walletIds,
        unorderedEquals([euroWallet, secondEuroWallet]),
      );
      expect(shared.budget.currency, 'EUR');
      expect(shared.budget.amountMinor, 1250);
      expect(find.text('2 wallets · EUR'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
