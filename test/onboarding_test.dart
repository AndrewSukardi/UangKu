import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:UangKu/core/assets/profile_avatars.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/onboarding/setup_progress.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/main.dart';
import 'package:UangKu/router.dart';
import 'package:UangKu/services/backup/backup_cipher.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/theme/glass.dart';
import 'package:UangKu/widgets/bank_picker_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/color_picker_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/profile_avatar.dart';

class _Storage extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};
  final pendingWrites = <String, Future<void>>{};
  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    for (final entry in values.entries)
      if (allowList == null || allowList.contains(entry.key))
        entry.key: entry.value,
  };

  @override
  Future<void> setString(String key, String value) async {
    await pendingWrites[key];
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

void main() {
  setUp(() => initializeDateFormatting());

  testWidgets('first launch restores a file without merge or profile setup', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final storage = _Storage();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final scope = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        appPreferencesStorageProvider.overrideWithValue(storage),
      ],
    );
    addTearDown(scope.dispose);
    final prefs = scope.read(appPreferencesProvider.notifier);
    await tester.runAsync(
      () => db.walletsDao.addWallet(
        name: 'Restored wallet',
        type: WalletType.cash,
        currency: 'IDR',
      ),
    );
    await prefs.set(profileNameKey, 'Ayu');
    await prefs.set(appThemeModeKey, 'dark');
    const password = 'backup test password';
    final file = await tester.runAsync(() async {
      final data = await BackupData.capture(db, prefs);
      return BackupCipher.save(data, password);
    });
    await db.delete(db.wallets).go();
    storage.values.clear();
    await prefs.load();
    const files = MethodChannel('com.andrew.uangku/backups');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(files, (
      call,
    ) async {
      expect(call.method, 'open');
      return {
        'bytes': file,
        'name': 'UangKu_phone.uangku',
        'modified': DateTime(2026, 1, 12).millisecondsSinceEpoch,
      };
    });
    router.go('/home');
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const MyApp()),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Restore backup');
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Scan QR code'), findsNothing);
    expect(find.text('Show QR code'), findsNothing);
    expect(find.text('Restore from Google Drive'), findsOneWidget);
    await tap('Upload backup file');
    expect(find.text('Backup found'), findsOneWidget);
    expect(find.text('UangKu_phone.uangku'), findsOneWidget);
    expect(find.text('Last modified'), findsOneWidget);
    expect(find.text('Backup size'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tap('Skip for now');
    expect(find.text('Backup found'), findsNothing);
    await tap('Upload backup file');
    await tap('Restore backup');
    await tester.enterText(find.byType(TextField), password);
    await tap('Continue');
    expect(find.text('Merge'), findsNothing);
    expect(find.textContaining('This replaces all'), findsOneWidget);
    await tap('Restore');
    expect(find.text('Backup restored.'), findsOneWidget);
    await tap('Done');
    expect(find.byType(MainPageShell), findsOneWidget);
    expect(find.text('Make it yours'), findsNothing);
    expect(storage.values[setupKey], setupComplete);
    expect(storage.values[profileNameKey], 'Ayu');
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect((await db.select(db.wallets).getSingle()).name, 'Restored wallet');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'new install resumes each step, saves drafts and wallets and exits to the selected transaction',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final storage = _Storage();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => db.select(db.wallets).get());
      router.go('/home');
      ProviderContainer? container;
      addTearDown(() => container?.dispose());
      Future<void> restart() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container?.dispose();
        final next = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            appPreferencesStorageProvider.overrideWithValue(storage),
          ],
        );
        container = next;
        await next.read(appPreferencesProvider.notifier).load();
        await tester.pumpWidget(
          UncontrolledProviderScope(container: next, child: const MyApp()),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      void expectHeader(int step) {
        final badge = find
            .ancestor(
              of: find.text('Step $step of 3'),
              matching: find.byType(Container),
            )
            .first;
        expect(
          tester.getTopRight(badge).dx,
          tester.getTopRight(find.byType(LinearProgressIndicator)).dx,
        );
        if (step == 1) {
          expect(find.text('UangKu'), findsOneWidget);
          final brand = find
              .ancestor(of: find.text('UangKu'), matching: find.byType(Row))
              .first;
          expect(
            find.descendant(of: brand, matching: find.byType(Image)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: brand, matching: find.byType(ClipOval)),
            findsNothing,
          );
        } else {
          expect(find.text('Raka'), findsOneWidget);
          final avatar = find.descendant(
            of: find.byType(ProfileAvatar),
            matching: find.byType(PortraitAvatar),
          );
          expect(
            tester.widget<PortraitAvatar>(avatar).portrait,
            ProfilePortrait.cat,
          );
        }
      }

      await restart();
      expect(find.text('One place for every wallet'), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsNothing);
      Rect actionRect(String label) => tester.getRect(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ElevatedButton>(),
        ),
      );
      final restore = actionRect('Restore backup');
      final receive = actionRect('Receive via QR');
      expect(restore.center.dy, receive.center.dy);
      expect(restore.right, lessThan(receive.left));
      expect(restore.width, receive.width);
      await tap(find.text('Receive via QR'));
      expect(find.textContaining('same Wi-Fi'), findsOneWidget);
      expect(find.text('Scan QR code'), findsOneWidget);
      expect(find.text('Show QR code'), findsNothing);
      expect(find.text('Restore backup'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(find.text('Set up new account'));
      expectHeader(1);
      expect(find.text('Restore backup'), findsNothing);
      expect(find.text('Receive via QR'), findsNothing);
      expect(find.text('Theme'), findsNothing);
      expect(find.text('Language'), findsNothing);
      await tap(
        find.byWidgetPredicate(
          (w) => w is PortraitAvatar && w.portrait == ProfilePortrait.cat,
        ),
      );
      await tester.enterText(find.byType(TextField), 'Raka');
      await tester.pumpAndSettle();
      await restart();
      expect(find.text('Raka'), findsOneWidget);
      expect(storage.values[profileAvatarKey], 'cat');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(find.text('Set up new account'));
      expect(find.text('Raka'), findsOneWidget);
      await tap(find.text('Continue'));
      expect(find.textContaining('Calm, clear'), findsNothing);
      expect(find.text('One place for every wallet'), findsNothing);
      expectHeader(2);
      expect(find.text('Preferences'), findsOneWidget);
      expect(find.text('Primary currency'), findsOneWidget);
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      ThemeMode? theme() =>
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
      expect(theme(), ThemeMode.system);
      await tap(find.text('Theme'));
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Glass Light'), findsNothing);
      await tap(find.text('Dark'));
      expect(theme(), ThemeMode.dark);
      await restart();
      expect(theme(), ThemeMode.dark);
      await tap(find.text('Theme'));
      await tap(find.text('Light'));
      expect(theme(), ThemeMode.light);
      await tap(find.text('Theme'));
      await tap(find.text('Glass Dark'));
      await restart();
      expect(theme(), ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.text('Theme'))).extension<GlassStyle>(),
        GlassStyle.dark,
      );
      await tap(find.text('Theme'));
      await tap(find.text('System'));
      expect(theme(), ThemeMode.system);
      await tap(find.text('Bahasa Indonesia'));
      await restart();
      expect(find.text('Langkah 2 dari 3'), findsOneWidget);
      expect(find.text('Preferensi'), findsOneWidget);
      await tap(find.text('English'));
      await tap(find.textContaining('USD'));
      await restart();
      expectHeader(2);
      expect(find.text('US Dollar'), findsOneWidget);
      final back = find.widgetWithIcon(
        OutlinedButton,
        PhosphorIconsBold.arrowLeft,
      );
      final next = find.widgetWithText(FilledButton, 'Set up your wallets');
      expect(
        tester.getSize(next).width,
        closeTo(tester.getSize(back).width * 3, 1),
      );
      await tap(back);
      expect(find.text('Raka'), findsOneWidget);
      await tap(find.text('Continue'));
      await tap(find.text('Set up your wallets'));
      expectHeader(3);
      final tilesBottom = tester
          .getBottomLeft(find.widgetWithText(ChoiceTile, 'Card'))
          .dy;
      for (final label in ['Wallet name *', 'Currency *']) {
        final header = find.widgetWithText(FormFieldHeader, label);
        expect(
          tester.getTopLeft(header).dy - tilesBottom,
          AppDimensions.space16,
        );
      }
      for (final type in ['Cash', 'Bank', 'E-Wallet', 'Card']) {
        final surface = tester.widget<FormFieldSurface>(
          find.descendant(
            of: find.widgetWithText(ChoiceTile, type),
            matching: find.byType(FormFieldSurface),
          ),
        );
        expect(surface.borderRadius, BorderRadius.circular(16));
      }
      expect(find.textContaining('USD'), findsWidgets);
      final clear = find.widgetWithText(OutlinedButton, 'Clear');
      expect(tester.widget<OutlinedButton>(clear).onPressed, isNull);
      await tap(find.text('Card'));
      expect(tester.widget<OutlinedButton>(clear).onPressed, isNotNull);
      expect(find.byType(BankPickerField), findsOneWidget);
      expect(find.byType(ColorPickerField), findsOneWidget);
      expect(find.text('Wallet color *'), findsOneWidget);
      await tap(find.text('Bank'));
      expect(find.byType(BankPickerField), findsOneWidget);
      await tap(find.byType(BankPickerField));
      await tap(find.text('Bank Central Asia'));
      await restart();
      expect(find.text('Bank Central Asia'), findsOneWidget);
      expect(find.text('BCA'), findsOneWidget);
      await tap(find.text('Cash'));
      await tester.enterText(
        find.byKey(const ValueKey('wallet-name')),
        'Pocket',
      );
      await tester.pumpAndSettle();
      await tap(find.byKey(const ValueKey('initial-balance')));
      for (final digit in ['4', ',', '2', '5']) {
        await tap(find.text(digit));
      }
      await restart();
      expectHeader(3);
      expect(find.text('Pocket'), findsOneWidget);
      expect(find.text('4,25'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 3'), findsOneWidget);
      await tap(find.text('Set up your wallets'));
      final add = find.text('Add wallet to list');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      final addButton = find.ancestor(
        of: add,
        matching: find.bySubtype<ElevatedButton>(),
      );
      final clearRect = tester.getRect(clear);
      final addRect = tester.getRect(addButton);
      expect(clearRect.right, lessThan(addRect.left));
      expect(clearRect.center.dy, addRect.center.dy);
      expect(clearRect.width, lessThan(addRect.width));
      expect(tester.widget<OutlinedButton>(clear).onPressed, isNotNull);
      final nameField = find.byKey(const ValueKey('wallet-name'));
      final mountedName = tester.element(nameField);
      final mountedColor = tester.element(find.byType(ColorPickerField));
      // Force separate frames for the insert, form reset and preference write.
      final databaseReady = Completer<void>();
      final preferencesReady = Completer<void>();
      final hold = db.transaction(() => databaseReady.future);
      storage.pendingWrites[setupKey] = preferencesReady.future;
      await tester.tap(add);
      await tester.pump();
      databaseReady.complete();
      await hold;
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Wallet name is required'), findsNothing);
      expect(
        find.textContaining('You already have a wallet named'),
        findsNothing,
      );
      expect(find.text('Your wallets'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(clear).onPressed, isNull);
      expect(tester.getRect(addButton), addRect);
      // Saving must not remount the form and replay its entrance animations.
      expect(tester.element(nameField), same(mountedName));
      expect(tester.element(find.byType(ColorPickerField)), same(mountedColor));
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: nameField, matching: find.byType(TextField)),
            )
            .controller!
            .text,
        isEmpty,
      );
      preferencesReady.complete();
      storage.pendingWrites.remove(setupKey);
      await tester.pumpAndSettle();
      expect(find.text('Wallet name is required'), findsNothing);
      await tester.enterText(nameField, 'Pocket');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You already have a wallet named'),
        findsOneWidget,
      );
      await tap(clear);
      expect(find.text('Pocket'), findsOneWidget);
      expect(tester.element(nameField), same(mountedName));
      expect(
        find.textContaining('You already have a wallet named'),
        findsNothing,
      );
      expect(find.text('Wallet name is required'), findsNothing);
      await restart();
      expect(find.text('Pocket'), findsOneWidget);
      expect(find.text('Continue with 1 wallet'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('wallet-name')),
        'Travel',
      );
      await tester.pumpAndSettle();
      await tap(find.text('Continue with 2 wallets'));
      await restart();
      expect(find.text('Your wallets are ready'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsRegular.trash), findsNothing);
      expect(find.text('Transfer'), findsOneWidget);
      final wallets = await db.select(db.wallets).get();
      expect(wallets.map((w) => w.name), ['Pocket', 'Travel']);
      expect(wallets.map((w) => w.currency), ['USD', 'USD']);
      expect(wallets.first.initialBalanceMinor, 425);
      await tap(find.text('Income'));
      expect(find.byType(TransactionPage), findsOneWidget);
      expect(
        tester
            .widget<TransactionPage>(find.byType(TransactionPage))
            .initial
            ?.type,
        TxType.income,
      );
      expect(storage.values[setupKey], setupComplete);
      Navigator.pop(tester.element(find.byType(TransactionPage)));
      await tester.pumpAndSettle();
      await restart();
      expect(find.text('Your wallets are ready'), findsNothing);
      expect(find.byType(MainPageShell), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'continuing with a saved wallet asks before discarding an unfinished card',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(
        () => db.walletsDao.addWallet(
          name: 'Pocket',
          type: WalletType.cash,
          currency: 'IDR',
        ),
      );
      final storage = _Storage();
      final form = WalletFormData()
        ..setKind(WalletKind.creditCard)
        ..nameController.text = 'Unfinished card';
      storage.values[setupKey] = SetupProgress.encode(
        SetupStep.wallets,
        1,
        form,
        'IDR',
        '',
      );
      form.dispose();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appPreferencesProvider.notifier).load();
      router.go('/home');
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const MyApp()),
      );
      await tester.pumpAndSettle();

      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      const next = 'Continue with 1 wallet';
      await tap(next);
      expect(find.text('Unsaved wallet changes'), findsOneWidget);
      await tap('Keep editing');
      expect(find.text('Unfinished card'), findsOneWidget);
      expect(find.byType(BankPickerField), findsOneWidget);
      await tap(next);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unfinished card'), findsOneWidget);
      await tap(next);
      await tap('Proceed');
      expect(find.text('Your wallets are ready'), findsOneWidget);
      expect(find.text('Pocket'), findsOneWidget);
      expect((await db.select(db.wallets).getSingle()).name, 'Pocket');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unfinished card'), findsNothing);
      expect(find.byType(BankPickerField), findsNothing);
      await tap(next);
      expect(find.text('Your wallets are ready'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'removing a setup wallet preserves other wallets and the unfinished form',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() async {
        for (final name in ['Pocket', 'Travel']) {
          await db.walletsDao.addWallet(
            name: name,
            type: WalletType.cash,
            currency: 'IDR',
          );
        }
      });
      final storage = _Storage();
      final form = WalletFormData();
      form.initialBalance.value = 60000000;
      storage.values[setupKey] = SetupProgress.encode(
        SetupStep.wallets,
        2,
        form,
        'IDR',
        '',
      );
      form.dispose();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appPreferencesProvider.notifier).load();
      router.go('/home');
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const MyApp()),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final pocket = find.byTooltip('Remove Pocket');
      final travel = find.byTooltip('Remove Travel');
      await tap(pocket);
      await tap(find.text('Cancel'));
      expect(pocket, findsOneWidget);
      expect(travel, findsOneWidget);
      await tap(pocket);
      await tap(find.text('Delete'));
      expect(pocket, findsNothing);
      expect(travel, findsOneWidget);
      expect(find.text('Continue with 1 wallet'), findsOneWidget);
      expect((await db.select(db.wallets).getSingle()).name, 'Travel');
      await tap(travel);
      await tap(find.text('Delete'));
      expect(find.text('Your wallets'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'))
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      container.invalidate(setupProgressProvider);
      final resumed = (await container.read(setupProgressProvider.future))!;
      expect(resumed.wallets, isEmpty);
      expect(resumed.draft['count'], 0);
      expect(resumed.draft['balance'], 60000000);
    },
  );

  testWidgets(
    'dark narrow screen shares space between keyboards and goes to Home',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      final storage = _Storage();
      final form = WalletFormData();
      storage.values.addAll({
        appThemeModeKey: 'dark',
        profileNameKey: 'Raka',
        setupKey: SetupProgress.encode(SetupStep.wallets, 0, form, 'IDR', ''),
      });
      form.dispose();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => db.select(db.wallets).get());
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appPreferencesProvider.notifier).load();
      router.go('/home');
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const MyApp()),
      );
      await tester.pumpAndSettle();
      final name = find.byKey(const ValueKey('wallet-name'));
      expect(Theme.of(tester.element(name)).brightness, Brightness.dark);
      await tester.enterText(name, 'Cash');
      tester.view.viewInsets = const FakeViewPadding(bottom: 266);
      await tester.pumpAndSettle();
      final balance = find.byKey(const ValueKey('initial-balance'));
      await tester.ensureVisible(balance);
      await tester.pumpAndSettle();
      await tester.tap(balance);
      await tester.pumpAndSettle();
      final pad = find.byType(NumberPad);
      expect(tester.getTopLeft(pad).dy, 568 - 266);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(pad).dy, 568 - 266);
      await tester.tap(find.text('5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('000'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NumberPad), findsNothing);
      await tester.tap(find.text('Continue with 1 wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer'), findsNothing);
      expect(find.text('Add your first transaction'), findsNothing);
      expect(find.text('Expense'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
      final home = find.widgetWithText(FilledButton, 'Go to home screen');
      expect(
        find.descendant(
          of: home,
          matching: find.byIcon(PhosphorIconsBold.arrowRight),
        ),
        findsOneWidget,
      );
      await tester.tap(home);
      await tester.pumpAndSettle();
      expect(find.byType(MainPageShell), findsOneWidget);
      expect(
        (await db.select(db.wallets).getSingle()).initialBalanceMinor,
        5000,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'a credit card draft restores its issuer, color, currency, rate and billing details',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'uangku-setup-card',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/wallet.sqlite');
      final first = AppDatabase(NativeDatabase(file));
      final bank =
          (await first.banksDao
                  .watchBanks(forWalletType: WalletType.creditCard)
                  .first)
              .first
              .bank;
      final form = WalletFormData(currency: 'USD')
        ..setKind(WalletKind.creditCard)
        ..selectBank(bank)
        ..setColor('#224466');
      form.creditLimit.value = 99999;
      form.statementDayController.text = '21';
      form.dueDayController.text = '5';
      final storage = _Storage();
      storage.values[setupKey] = SetupProgress.encode(
        SetupStep.wallets,
        0,
        form,
        'IDR',
        '16000',
      );
      form.dispose();
      await first.close();
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appPreferencesStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appPreferencesProvider.notifier).load();
      final progress = (await container.read(setupProgressProvider.future))!;
      final restored = progress.restoreWallet('IDR');
      addTearDown(restored.dispose);
      expect(restored.isValid, isTrue);
      await restored.create(db, base: 'IDR', rate: progress.draft['rate']);
      final card = await db.select(db.wallets).getSingle();
      expect(card.type, WalletType.creditCard);
      expect(card.bankId, bank.id);
      expect(card.currency, 'USD');
      expect(card.color, '#224466');
      expect(card.initialBalanceMinor, 0);
      expect(card.creditLimitMinor, 99999);
      expect(card.statementDay, 21);
      expect(card.dueDay, 5);
      expect((await db.loadRates()).rate('USD', 'IDR')?.display, '16000');
      // Simulate closing after the insert but before the preference write.
      container.invalidate(setupProgressProvider);
      final resumed = (await container.read(setupProgressProvider.future))!;
      expect(resumed.wallets.single.id, card.id);
      expect(resumed.draft, isEmpty);
    },
  );

  test(
    'a previous installation keeps its wallets and bypasses setup',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'uangku-onboarding',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/wallet.sqlite');
      final previous = AppDatabase(NativeDatabase(file));
      await previous.walletsDao.addWallet(
        name: 'Cash',
        type: WalletType.cash,
        currency: 'IDR',
        initialBalanceMinor: 75000,
      );
      await previous.close();
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      expect(await container.read(setupProgressProvider.future), isNull);
      final existing = await db.select(db.wallets).getSingle();
      expect(existing.name, 'Cash');
      expect(existing.initialBalanceMinor, 75000);
    },
  );
}
