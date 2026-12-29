import 'dart:convert';
import 'dart:io';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/initial_schema.dart';
import 'package:UangKu/core/database/schema_migrations.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/features/settings/backup_page.dart';
import 'package:UangKu/features/settings/backup_dialog.dart';
import 'package:UangKu/widgets/success_indicator.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:UangKu/services/backup/backup_cipher.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/services/backup/drive_backups.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:UangKu/services/backup/phone_transfer.dart';
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

// Exercise a real SQLite restore into a newer layout without changing the
// production database or requiring a new generated Drift schema in this test.
class _NewerDatabase extends AppDatabase {
  _NewerDatabase({this.needsMigration = false, File? file})
    : super(file == null ? NativeDatabase.memory() : NativeDatabase(file));

  final bool needsMigration;

  @override
  SchemaMigrations get migrations => SchemaMigrations([
    ...appMigrations.steps,
    [
      'ALTER TABLE wallets ADD COLUMN old_label TEXT',
      "UPDATE wallets SET old_label = name || ' account'",
    ],
    [
      if (needsMigration)
        'ALTER TABLE wallets ADD COLUMN label TEXT NOT NULL'
      else
        'ALTER TABLE wallets RENAME COLUMN old_label TO label',
      'ALTER TABLE wallets ADD COLUMN visible INTEGER NOT NULL DEFAULT 1',
      'ALTER TABLE wallets ADD COLUMN priority INTEGER NOT NULL DEFAULT 7',
      'CREATE TABLE extra_rates (id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'source TEXT NOT NULL REFERENCES currencies(code), '
          'destination TEXT NOT NULL REFERENCES currencies(code), '
          'rate TEXT NOT NULL, effective_at TEXT NOT NULL, CHECK (source <> destination))',
    ],
  ]);

  late final _newWallets = _NewerWallets(this, needsMigration);

  @override
  $WalletsTable get wallets => _newWallets;

  @override
  List<drift.DatabaseSchemaEntity> get allSchemaEntities => [
    ...super.allSchemaEntities,
    _ExtraRates(this),
  ];
}

class _ExtraRates extends $ExchangeRatesTable {
  _ExtraRates(super.attachedDatabase);

  @override
  String get actualTableName => 'extra_rates';
}

class _NewerWallets extends $WalletsTable {
  _NewerWallets(super.attachedDatabase, this.needsMigration);

  final bool needsMigration;

  @override
  List<drift.GeneratedColumn> get $columns => [
    drift.GeneratedColumn<String>(
      'label',
      actualTableName,
      !needsMigration,
      type: drift.DriftSqlType.string,
    ),
    ...super.$columns.reversed,
    drift.GeneratedColumn<bool>(
      'visible',
      actualTableName,
      false,
      type: drift.DriftSqlType.bool,
      defaultValue: const drift.Constant(true),
    ),
    drift.GeneratedColumn<int>(
      'priority',
      actualTableName,
      false,
      type: drift.DriftSqlType.int,
      defaultValue: const drift.Constant(7),
    ),
  ];
}

class MemorySettings extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};
  bool get fail => values.containsKey('simulateFailure');
  set fail(bool value) {
    if (value) {
      values['simulateFailure'] = 'true';
    } else {
      values.remove('simulateFailure');
    }
  }

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => {
    ...values,
  };
  @override
  Future<void> setString(String key, String value) async {
    if (fail) throw StateError('disk error');
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting());
  testWidgets(
    'save an unlocked phone backup and restore it without a password',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final storage = MemorySettings();
      final files = tester.binding.defaultBinaryMessenger;
      Uint8List? saved;
      files.setMockMethodCallHandler(backupFiles, (call) async {
        if (call.method == 'open') {
          return {'name': 'UangKu.uangku', 'bytes': saved};
        }
        expect(call.method, 'save');
        expect(call.arguments['local'], true);
        saved = call.arguments['bytes'] as Uint8List;
        return 'Downloads';
      });
      files.setMockMethodCallHandler(
        const MethodChannel('com.andrew.uangku/appearance'),
        (call) async => null,
      );
      await tester.runAsync(() async {
        await db.walletsDao.addWallet(
          name: 'Phone',
          type: WalletType.cash,
          currency: 'IDR',
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesStorageProvider.overrideWithValue(storage),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const BackupPage()),
        ),
      );
      Future<void> tap(String action) async {
        await tester.ensureVisible(find.text(action));
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('anyone with the file'), findsOneWidget);
      await tap('Save to phone');
      expect(find.text('Backup saved'), findsOneWidget);
      expect(BackupFile.isLocked(saved!), isFalse);
      expect(
        BackupData.parse(db, await BackupFile.open(saved!, null)).wallets,
        1,
      );
      await tap('Done');
      await db.delete(db.wallets).go();
      await tap('Restore backup');
      await tap('Upload backup file');
      await tap('Restore backup');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Merge data'), findsOneWidget);
      expect(await db.select(db.wallets).get(), isEmpty);
      await tap('Merge data');
      expect((await db.select(db.wallets).getSingle()).name, 'Phone');
    },
  );

  testWidgets('local and cloud saves show progress and a lasting summary', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 865);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final id = await db.walletsDao.addWallet(
        name: 'Cash',
        type: WalletType.cash,
        currency: 'IDR',
      );
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: id,
        amountMinor: 4000,
        occurredAt: DateTime(2026),
      );
    });
    final storage = MemorySettings();
    const files = MethodChannel('com.andrew.uangku/backups');
    const appearance = MethodChannel('com.andrew.uangku/appearance');
    var privacy = false;
    late Uint8List phoneBackup;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appearance, (
      call,
    ) async {
      if (call.method == 'getIcon') return 'aqua';
      if (call.method == 'getPrivacyScreen') return privacy;
      if (call.method == 'setPrivacyScreen') privacy = call.arguments as bool;
      return null;
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(files, (
      call,
    ) async {
      expect(call.method, 'save');
      expect(call.arguments['local'], isTrue);
      phoneBackup = call.arguments['bytes'] as Uint8List;
      expect(BackupFile.isLocked(phoneBackup), isTrue);
      return 'Downloads';
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesStorageProvider.overrideWithValue(storage),
          appDatabaseProvider.overrideWithValue(db),
          connectDriveProvider.overrideWithValue(
            () async => DriveBackups(
              'sam@example.org',
              MockClient((request) async {
                if (request.method == 'GET') {
                  return http.Response(
                    '{"files":[]}',
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                if (request.method == 'POST') {
                  expect(
                    jsonDecode(request.body)['appProperties']['uangkuLock'],
                    'password',
                  );
                  return http.Response(
                    '',
                    200,
                    headers: {
                      'location': 'https://www.googleapis.com/upload/session',
                    },
                  );
                }
                expect(request.method, 'PUT');
                expect(BackupFile.isLocked(request.bodyBytes), isTrue);
                return http.Response(
                  '{"id":"saved"}',
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }),
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const BackupPage()),
      ),
    );
    expect(find.text('Not set'), findsNWidgets(2));
    expect(find.text('Data & settings'), findsOneWidget);
    expect(find.text('Google Drive or a backup file'), findsOneWidget);
    final detail = find.textContaining('Saved to ');
    Future<void> save(String button, String destination) async {
      final index = button == 'Save to Google Drive' ? 1 : 0;
      final fields = find.byType(TextField);
      final password = '$destination backup password';
      await tester.enterText(fields.at(index), password);
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(index + 1), password);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      if (button == 'Save to Google Drive') {
        expect(find.text('Cloud storage ready'), findsOneWidget);
        expect(find.text('Google Drive · sam@example.org'), findsOneWidget);
        expect(find.text('Auto-discovery'), findsOneWidget);
        await tester.tap(find.text('Back up now'));
        await tester.pumpAndSettle();
      }
      expect(fields, findsNWidgets(3));
      final label = find.textContaining('$destination · Today, ');
      expect(label, findsNWidgets(2));
      expect(find.byType(SuccessIndicator), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AlertDialog), matching: detail),
        findsOneWidget,
      );
      expect(find.text('Backup saved'), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 5));
      expect(detail, findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(detail, findsNothing);
      expect(fields, findsNWidgets(2));
      expect(find.text(password), findsNothing);
    }

    await save('Save locked backup', 'Downloads');
    await tester.runAsync(() async {
      final data = await BackupFile.open(
        phoneBackup,
        'Downloads backup password',
      );
      expect(BackupData.parse(db, data).wallets, 1);
    });
    expect(find.text('Up to date'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    await save('Save to Google Drive', 'Google Drive');
    expect(find.text('Up to date'), findsNWidgets(2));
    await setPrivacyScreen(true);
    await tester.pumpAndSettle();
    expect(find.text('Up to date'), findsNothing);
    await save('Save locked backup', 'Downloads');
    expect(find.text('Up to date'), findsOneWidget);
    await db.walletsDao.addWallet(
      name: 'Travel',
      type: WalletType.cash,
      currency: 'IDR',
    );
    await tester.pumpAndSettle();
    expect(find.text('Up to date'), findsNothing);
    expect(find.text('Saved'), findsNWidgets(2));
    final phone = tester.widget<CircleAvatar>(find.byType(CircleAvatar).first);
    for (final saved in tester.elementList(find.text('Saved'))) {
      final badge = saved.findAncestorWidgetOfExactType<DecoratedBox>()!;
      expect((badge.decoration as BoxDecoration).color, phone.backgroundColor);
    }
  });

  testWidgets('local and cloud dates stay independent when cancelled', (
    tester,
  ) async {
    final storage = MemorySettings();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final scope = ProviderContainer(
      overrides: [
        appPreferencesStorageProvider.overrideWithValue(storage),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(scope.dispose);
    final prefs = scope.read(appPreferencesProvider.notifier);
    await prefs.set(localBackupKey, '2025-01-10T02:04:05Z|Downloads');
    await prefs.set(cloudBackupKey, '2026-02-14T04:07:06Z|Google Drive');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(theme: AppTheme.light, home: const BackupPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Downloads · '), findsOneWidget);
    expect(find.textContaining('Google Drive · '), findsOneWidget);
    expect(find.textContaining('2025'), findsOneWidget);
    expect(find.textContaining('2026'), findsOneWidget);
    final fields = find.byType(TextField);
    List<bool> hidden() => tester
        .widgetList<TextField>(fields)
        .map((field) => field.obscureText)
        .toList();
    expect(hidden(), [true, true]);
    await tester.tap(find.text('Save locked backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use at least 8'), findsOneWidget);
    await tester.enterText(fields.first, 'long password');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show password').first);
    await tester.pumpAndSettle();
    expect(hidden(), [false, true, true]);
    await tester.tap(find.byTooltip('Show confirmation password'));
    await tester.pumpAndSettle();
    expect(hidden(), [false, false, true]);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pumpAndSettle();
    expect(hidden(), [true, false, true]);
    await tester.enterText(fields.at(1), 'different password');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save locked backup'));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(find.textContaining('Saved to '), findsNothing);
    await tester.ensureVisible(find.text('Restore backup'));
    await tester.pumpAndSettle();
    const files = MethodChannel('com.andrew.uangku/backups');
    var opened = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(files, (
      call,
    ) async {
      opened = call.method == 'open';
      return null;
    });
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    await tester.tap(find.text('Upload backup file'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(storage.values[localBackupKey], endsWith('|Downloads'));
    expect(storage.values[cloudBackupKey], endsWith('|Google Drive'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'restore previews both choices and reports additions or replacements',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final scope = ProviderContainer(
        overrides: [
          appPreferencesStorageProvider.overrideWithValue(MemorySettings()),
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(scope.dispose);
      final bytes = (await tester.runAsync(() async {
        await db.walletsDao.addWallet(
          name: 'Backup',
          type: WalletType.cash,
          currency: 'IDR',
        );
        final prefs = scope.read(appPreferencesProvider.notifier);
        await prefs.set(profileNameKey, 'Backup profile');
        final data = await BackupData.capture(
          db,
          scope.read(appPreferencesProvider.notifier),
        );
        await prefs.set(profileNameKey, 'Local profile');
        await db.walletsDao.addWallet(
          name: 'Local',
          type: WalletType.cash,
          currency: 'IDR',
        );
        return data;
      }))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => BackupDialog.restore(
                      read: () async => bytes,
                      allowMerge: true,
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      for (final merge in [true, false]) {
        await tester.tap(find.text('Open'));
        await tester.pump();
        expect(find.text('Reading backup…'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('Merge data'), findsOneWidget);
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isFalse,
        );
        if (merge) {
          await tester.tap(find.text('Restore profile and settings'));
          await tester.pumpAndSettle();
        } else {
          await tester.tap(find.text('Fully replace'));
          await tester.pumpAndSettle();
          expect(find.byType(CheckboxListTile), findsNothing);
          expect(find.textContaining('This replaces all'), findsOneWidget);
        }
        await tester.tap(find.text(merge ? 'Merge data' : 'Replace all data'));
        await tester.pump();
        expect(
          find.text(merge ? 'Merging data…' : 'Restoring backup…'),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(find.byType(SuccessIndicator), findsOneWidget);
        expect(
          find.text(merge ? 'Merge complete' : 'Backup restored.'),
          findsOneWidget,
        );
        expect(find.text('0'), merge ? findsNWidgets(2) : findsOneWidget);
        expect(await db.select(db.wallets).get(), hasLength(merge ? 2 : 1));
        expect(scope.read(settingProvider(profileNameKey)), 'Backup profile');
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
      }
    },
  );

  test('file names sort by the local snapshot date and time', () {
    expect(
      BackupData.filename(DateTime(2026, 2, 3, 9, 5, 1, 7)),
      'UangKu_2026-02-03_09-05-01_007.uangku',
    );
  });

  test(
    'file encryption is authenticated and rejects the wrong password',
    () async {
      final bytes = utf8.encode('UangKu test');
      final saved = await BackupCipher.save(bytes, 'example long password');
      expect(BackupFile.isLocked(saved), isTrue);
      await expectLater(BackupFile.open(saved, null), throwsFormatException);
      expect(await BackupCipher.open(saved, 'example long password'), bytes);
      await expectLater(
        BackupCipher.open(saved, 'a different password'),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
      saved.last ^= 1;
      await expectLater(
        BackupCipher.open(saved, 'example long password'),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'a single scan transfers an encrypted payload over a real socket',
    () async {
      final bytes = secureBytes(100000);
      final sender = await PhoneTransfer.bind(
        InternetAddress.loopbackIPv4,
        bytes,
      );
      addTearDown(sender.close);
      await expectLater(
        PhoneTransfer.receive(sender.code),
        throwsFormatException,
      );
      expect(
        await PhoneTransfer.receive(sender.code, allowLoopback: true),
        bytes,
      );
      expect(await sender.sent, isTrue);
      await expectLater(
        PhoneTransfer.receive(sender.code, allowLoopback: true),
        throwsA(isA<SocketException>()),
      );
    },
  );

  testWidgets(
    'backup restores shared and native settings and supports older files',
    (tester) async {
      const channel = MethodChannel('com.andrew.uangku/appearance');
      var icon = 'midnight';
      var privacy = true;
      var refuseIcon = false;
      final writes = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        switch (call.method) {
          case 'getIcon':
            return icon;
          case 'getPrivacyScreen':
            return privacy;
          case 'setIcon':
            if (refuseIcon) throw PlatformException(code: 'unsupported');
            icon = call.arguments as String;
          case 'setPrivacyScreen':
            privacy = call.arguments as bool;
          default:
            throw MissingPluginException();
        }
        writes.add(call.method);
        return null;
      });
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final storage = MemorySettings();
      final container = ProviderContainer(
        overrides: [appPreferencesStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      final prefs = container.read(appPreferencesProvider.notifier);
      await tester.runAsync(() async {
        const saved = {
          profileNameKey: 'Sam',
          profileAvatarKey: 'bear',
          appThemeModeKey: 'dark',
          appLanguageKey: 'indonesian',
          timeFormatKey: 'hour12',
          defaultCurrencyKey: 'USD',
          savedLoanPeopleKey: '["Adi"]',
          'first_day_of_week': '1',
        };
        for (final entry in saved.entries) {
          await prefs.set(entry.key, entry.value);
        }
        await prefs.set(cloudBackupKey, 'this device');
        final bytes = await BackupData.capture(db, prefs);
        final json = jsonDecode(utf8.decode(bytes)) as Map;
        expect(json['appearance'], {'icon': 'midnight', 'privacy': true});
        expect(json['preferences'], {...saved, setupKey: 'complete'});
        final backup = await BackupData.read(db, bytes);
        icon = 'aqua';
        privacy = false;
        await prefs.set(appLanguageKey, 'english');
        await backup.restore(db, prefs, mode: RestoreMode.merge);
        expect(writes, isEmpty);
        expect(storage.values[appLanguageKey], 'english');

        // Retry the native handoff after a restart during preference writes.
        storage.fail = true;
        await expectLater(
          backup.restore(db, prefs),
          throwsA(isA<PendingRestoreException>()),
        );
        storage.fail = false;
        await BackupData.finishPendingRestore(db, prefs);
        expect(icon, 'midnight');
        expect(privacy, isTrue);
        expect(await prefs.snapshot(), {...saved, setupKey: 'complete'});
        expect(storage.values[cloudBackupKey], 'this device');
        writes.clear();
        icon = 'white';
        json.remove('appearance');
        await BackupData.parse(
          db,
          utf8.encode(jsonEncode(json)),
        ).restore(db, prefs);
        expect(writes, isEmpty);
        expect(icon, 'white');

        json['appearance'] = {'privacy': false, 'icon': 'midnight'};
        final disabled = BackupData.parse(db, utf8.encode(jsonEncode(json)));
        await disabled.restore(
          db,
          prefs,
          mode: RestoreMode.merge,
          restoreSettingsOnMerge: true,
        );
        expect(privacy, isTrue);
        expect(icon, 'midnight');
        expect(writes, ['setIcon']);

        refuseIcon = true;
        icon = 'white';
        var warned = false;
        await backup.restore(db, prefs, onAppearanceError: () => warned = true);
        expect(warned, isTrue);
        expect(icon, 'white');
        expect(
          await db
              .customSelect(
                "SELECT 1 FROM sqlite_master WHERE name='pending_restore'",
              )
              .get(),
          isEmpty,
        );
        json['appearance'] = {'icon': 'unrecognized'};
        expect(
          () => BackupData.parse(db, utf8.encode(jsonEncode(json))),
          throwsFormatException,
        );
      });
    },
  );

  group('portable backups', () {
    late AppDatabase db;
    late AppPreferences prefs;
    late MemorySettings storage;
    late Uint8List bytes;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      storage = MemorySettings();
      final scope = ProviderContainer(
        overrides: [appPreferencesStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(scope.dispose);
      prefs = scope.read(appPreferencesProvider.notifier);
      await prefs.set(profileNameKey, 'Alex');
      await prefs.set(localBackupKey, 'source');
      final icon = await db.iconsDao.addCustomIcon(
        name: 'Custom',
        bytes: Uint8List.fromList([0, 1, 255]),
      );
      final wallet = await db.walletsDao.addWallet(
        name: 'Travel',
        type: WalletType.cash,
        currency: 'IDR',
        iconId: icon,
      );
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: wallet,
        amountMinor: 150000,
        occurredAt: DateTime(2026),
      );
      bytes = await BackupData.capture(db, prefs);
      await prefs.set(profileNameKey, 'Other');
      await prefs.set(localBackupKey, 'destination');
      await db.walletsDao.addWallet(
        name: 'New',
        type: WalletType.cash,
        currency: 'IDR',
      );
    });

    test(
      'transaction photos restore and follow remapped IDs on merge',
      () async {
        final original = await db.select(db.transactions).getSingle();
        final photo = Uint8List.fromList([255, 216, 255, 217]);
        final second = Uint8List.fromList([255, 216, 1, 255, 217]);
        await db.transactionsDao.setPhotos(original.id, [photo, second]);
        final backup = await BackupData.read(
          db,
          await BackupData.capture(db, prefs),
        );
        await db.transactionsDao.deleteEntry(original.id);
        await backup.restore(db, prefs, mode: RestoreMode.merge);
        final imported = await db.select(db.transactions).getSingle();
        expect(imported.id, isNot(original.id));
        expect(await db.transactionsDao.watchPhotos(imported.id).first, [
          photo,
          second,
        ]);
        await db.transactionsDao.setPhoto(imported.id, null);
        await backup.restore(db, prefs, mode: RestoreMode.merge);
        expect(await db.select(db.transactionPhotos).get(), isEmpty);
        await backup.restore(db, prefs);
        expect(await db.transactionsDao.watchPhotos(original.id).first, [
          photo,
          second,
        ]);
      },
    );

    test('unlinked loan entries retain their balance after restore', () async {
      final dao = db.transactionsDao;
      final planId = await dao.borrowMoney(
        counterparty: 'Dina',
        currency: 'IDR',
        amountMinor: 5000,
        occurredAt: DateTime(2026, 1, 1),
      );
      await dao.payDebt(
        planId: planId,
        amountMinor: 1500,
        occurredAt: DateTime(2026, 1, 2),
      );
      final backup = await BackupData.read(
        db,
        await BackupData.capture(db, prefs),
      );
      await db.plansDao.deleteLoan(planId);
      await backup.restore(db, prefs);
      final entries = await dao.planEntries(planId).get();
      expect(entries, hasLength(2));
      expect(entries.map((entry) => entry.tx.walletId), everyElement(isNull));
      expect(await dao.planOutstanding(planId), 3500);
    });

    test('a single-photo v3 backup restores as the first attachment', () async {
      final data = jsonDecode(utf8.decode(bytes));
      final original = await db.select(db.transactions).getSingle();
      final photo = Uint8List.fromList([255, 216, 255, 217]);
      data['schema'] = 3;
      data['tables']['transaction_photos'] = {
        'columns': ['transaction_id', 'jpeg'],
        'rows': [
          [original.id, base64Encode(photo)],
        ],
      };
      final backup = await BackupData.read(
        db,
        Uint8List.fromList(utf8.encode(jsonEncode(data))),
      );
      await backup.restore(db, prefs);
      final row = await db.select(db.transactionPhotos).getSingle();
      expect(row.transactionId, original.id);
      expect(row.position, 0);
      expect(row.jpeg, photo);
    });

    test('replaying migrations matches a fresh Drift install', () async {
      final history = sqlite3.openInMemory();
      addTearDown(history.close);
      for (final sql in initialTableSql.followedBy(
        db.migrations.between(1, db.schemaVersion),
      )) {
        history.execute(sql);
      }
      final tables = history.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT GLOB 'sqlite_*'",
      );
      expect(
        tables.map((t) => t['name']),
        unorderedEquals(db.allTables.map((t) => t.actualTableName)),
      );
      for (final table in db.allTables) {
        final sql = 'PRAGMA table_info("${table.actualTableName}")';
        final fresh = await db.customSelect(sql).get();
        // Physical column order may differ after ALTER TABLE.
        expect(
          [
            for (final row in history.select(sql)) {...row}..remove('cid'),
          ],
          unorderedEquals([
            for (final row in fresh) {...row.data}..remove('cid'),
          ]),
          reason: table.actualTableName,
        );
      }
    });

    test(
      'a frozen schema 1 file still restores into the shipping database',
      () async {
        final file = await File('test/fixtures/backup_v1.json').readAsBytes();
        final backup = await BackupData.read(db, file);
        await backup.restore(db, prefs);
        final wallet = await db.select(db.wallets).getSingle();
        final entry = await db.select(db.transactions).getSingle();
        expect(wallet.initialBalanceMinor, 50000);
        expect(entry.walletId, wallet.id);
        expect(entry.amountMinor, 100000);
        expect(entry.note, 'Deposit');
        expect(
          (await db.walletsDao.getWalletBalance(wallet.id))!.balanceMinor,
          150000,
        );
        expect(storage.values[profileNameKey], 'Alex');
      },
    );

    test('same-version column reordering preserves the values', () async {
      final data = jsonDecode(utf8.decode(bytes));
      final tx = data['tables']['transactions'];
      tx['columns'] = (tx['columns'] as List).reversed.toList();
      tx['rows'] = [
        for (final row in tx['rows']) (row as List).reversed.toList(),
      ];
      await BackupData.parse(
        db,
        utf8.encode(jsonEncode(data)),
      ).restore(db, prefs);
      final entry = await db.select(db.transactions).getSingle();
      expect(entry.amountMinor, 150000);
      expect(entry.walletId, (await db.select(db.wallets).getSingle()).id);
    });

    for (final mode in RestoreMode.values) {
      test(
        'upgrades an old backup with new columns and a new table on ${mode.name}',
        () async {
          final target = _NewerDatabase();
          addTearDown(target.close);
          final backup = await BackupData.read(target, bytes);
          expect(await backup.restore(target, prefs, mode: mode), (
            wallets: 1,
            transactions: 1,
          ));
          final wallet = await target.select(target.wallets).getSingle();
          expect(wallet.name, 'Travel');
          expect((await target.iconsDao.getIcon(wallet.iconId!))!.image, [
            0,
            1,
            255,
          ]);
          expect(
            (await target.walletsDao.getWalletBalance(wallet.id))!.balanceMinor,
            150000,
          );
          final fields = await target
              .customSelect('SELECT label, visible, priority FROM wallets')
              .getSingle();
          expect(fields.data, {
            'label': 'Travel account',
            'visible': 1,
            'priority': 7,
          });
          expect(
            await target.customSelect('SELECT * FROM extra_rates').get(),
            isEmpty,
          );
          expect(
            await target.customSelect('PRAGMA foreign_key_check').get(),
            isEmpty,
          );
          if (mode == RestoreMode.merge) {
            expect(await backup.restore(target, prefs, mode: mode), (
              wallets: 0,
              transactions: 0,
            ));
          }
        },
      );
    }

    Future<File> installedCopy() async {
      final directory = await Directory.systemTemp.createTemp(
        'uangku-upgrade-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/installed.sqlite');
      await BackupData.parse(db, bytes).restore(db, prefs);
      await db.customStatement('VACUUM INTO ?', [file.path]);
      return file;
    }

    test(
      'an installed database and a backup run the same migrations once',
      () async {
        final file = await installedCopy();
        final installed = _NewerDatabase(file: file);
        final restored = _NewerDatabase();
        addTearDown(restored.close);
        try {
          await BackupData.parse(restored, bytes).restore(restored, prefs);
          for (final table in installed.allTables) {
            final query = 'SELECT * FROM "${table.actualTableName}"';
            final actual = await installed.customSelect(query).get();
            final expected = await restored.customSelect(query).get();
            expect(
              actual.map((row) => row.data),
              unorderedEquals(expected.map((row) => row.data)),
              reason: table.actualTableName,
            );
          }
          expect(
            (await installed.customSelect('PRAGMA foreign_keys').getSingle())
                .data
                .values
                .single,
            1,
          );
          expect(
            (await installed.customSelect('PRAGMA user_version').getSingle())
                .data
                .values
                .single,
            installed.schemaVersion,
          );
          expect(
            (await installed.walletsDao.getWalletBalance(1))!.balanceMinor,
            150000,
          );
          await expectLater(
            installed.customStatement('DELETE FROM icons WHERE is_builtin = 1'),
            throwsA(anything),
          );
          await installed.customStatement(
            "UPDATE wallets SET label = 'User edit'",
          );
        } finally {
          await installed.close();
        }
        final reopened = _NewerDatabase(file: file);
        addTearDown(reopened.close);
        expect(
          (await reopened.customSelect('SELECT label FROM wallets').getSingle())
              .data['label'],
          'User edit',
        );
      },
    );

    test(
      'a failed second migration rolls back the file and its version',
      () async {
        final file = await installedCopy();
        final broken = _NewerDatabase(file: file, needsMigration: true);
        try {
          await expectLater(
            broken.customSelect('SELECT 1').get(),
            throwsA(anything),
          );
        } finally {
          await broken.close();
        }
        final original = sqlite3.open(file.path);
        addTearDown(original.close);
        expect(original.userVersion, db.schemaVersion);
        expect(
          original.select('SELECT * FROM wallets').columnNames,
          isNot(contains('old_label')),
        );
        expect(
          original.select('SELECT name FROM wallets').single['name'],
          'Travel',
        );
        expect(
          original
              .select('SELECT * FROM v_wallet_balance')
              .single['balance_minor'],
          150000,
        );
      },
    );

    test(
      'intermediate versions keep edited values and skip earlier steps',
      () async {
        final target = _NewerDatabase();
        addTearDown(target.close);
        final data = jsonDecode(utf8.decode(bytes));
        data['schema'] = db.schemaVersion + 1;
        final wallets = data['tables']['wallets'];
        wallets['columns'].insert(0, 'old_label');
        wallets['rows'].single.insert(0, 'Edited by user');
        // Exercise the isolate path for older files as well.
        data['padding'] = ' ' * (256 * 1024);
        final backup = await BackupData.read(
          target,
          utf8.encode(jsonEncode(data)),
        );
        await backup.restore(target, prefs);
        expect(
          (await target.customSelect('SELECT label FROM wallets').getSingle())
              .data['label'],
          'Edited by user',
        );
      },
    );

    test('a new required column without a migration blocks restore', () async {
      final target = _NewerDatabase(needsMigration: true);
      addTearDown(target.close);
      expect(() => BackupData.parse(target, bytes), throwsFormatException);
    });

    test(
      'missing, duplicate and unknown fields cannot masquerade as upgrades',
      () async {
        final newer = _NewerDatabase();
        addTearDown(newer.close);
        for (final target in [db, newer]) {
          final data = jsonDecode(utf8.decode(bytes));
          void rejected() => expect(
            () => BackupData.parse(target, utf8.encode(jsonEncode(data))),
            throwsFormatException,
          );
          final tables = data['tables'];
          final columns = tables['wallets']['columns'] as List;
          final rows = tables['wallets']['rows'] as List;
          final last = columns.last;
          columns.last = columns.first;
          rejected();
          columns.last = 'unknown';
          rejected();
          columns.last = last;
          final missing = tables.remove('budgets');
          rejected();
          tables['budgets'] = missing;
          columns.removeLast();
          rows.single.removeLast();
          rejected();
        }
        expect(await db.select(db.wallets).get(), hasLength(2));
        expect(storage.values[profileNameKey], 'Other');
      },
    );

    test(
      'restores rows, blobs, preferences and keeps device history',
      () async {
        final backup = BackupData.parse(db, bytes);
        expect(backup.wallets, 1);
        expect(backup.transactions, 1);
        await backup.restore(db, prefs);
        await backup.restore(db, prefs);
        final wallet = (await db.select(db.wallets).get()).single;
        expect(wallet.name, 'Travel');
        expect((await db.iconsDao.getIcon(wallet.iconId!))?.image, [0, 1, 255]);
        expect(
          (await db.select(db.transactions).get()).single.amountMinor,
          150000,
        );
        expect(storage.values[profileNameKey], 'Alex');
        expect(storage.values[localBackupKey], 'destination');
        expect(storage.values[setupKey], 'complete');
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        await expectLater(
          db.customStatement('DELETE FROM icons WHERE is_builtin = 1'),
          throwsA(anything),
        );
      },
    );

    test(
      'merge keeps local edits and settings, imports missing transactions only once',
      () async {
        final saved = BackupData.parse(db, bytes);
        final wallet = (await db.select(db.wallets).get()).first;
        await db.customStatement(
          "UPDATE wallets SET name='Renamed' WHERE id=?",
          [wallet.id],
        );
        await db.customStatement('DELETE FROM transactions');
        final added = await saved.restore(db, prefs, mode: RestoreMode.merge);
        expect(added, (wallets: 0, transactions: 1));
        expect(await saved.restore(db, prefs, mode: RestoreMode.merge), (
          wallets: 0,
          transactions: 0,
        ));
        expect((await db.select(db.wallets).get()).map((w) => w.name), [
          'Renamed',
          'New',
        ]);
        expect(storage.values[profileNameKey], 'Other');
        expect(storage.values[localBackupKey], 'destination');
        expect(
          (await db.select(db.transactions).get()).single.walletId,
          wallet.id,
        );
        expect(
          (await db.select(db.appIcons).get()).where(
            (icon) => icon.image != null,
          ),
          hasLength(1),
        );
      },
    );

    test(
      'merge remaps colliding IDs, duplicate wallet names, transfers, categories and budget links',
      () async {
        final source = AppDatabase(NativeDatabase.memory());
        addTearDown(source.close);
        final a = await source.walletsDao.addWallet(
          name: 'Travel',
          type: WalletType.cash,
          currency: 'IDR',
          initialBalanceMinor: 3000,
        );
        final b = await source.walletsDao.addWallet(
          name: 'Cash',
          type: WalletType.cash,
          currency: 'IDR',
        );
        await source.walletsDao.reconcileBalance(a, 5000);
        final category = await source.categoriesDao.addCategory(
          name: 'Lunch',
          type: CategoryType.expense,
        );
        await source.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: a,
          amountMinor: 250,
          occurredAt: DateTime(2026),
          categoryId: category,
        );
        await source.transactionsDao.addTransfer(
          fromWalletId: a,
          toWalletId: b,
          amountMinor: 1000,
          occurredAt: DateTime(2026),
        );
        await source.budgetsDao.addBudget(
          name: 'Food',
          currency: 'IDR',
          amountMinor: 500,
          categoryId: category,
          period: BudgetPeriod.monthly,
          walletIds: [a, b],
        );
        await prefs.set(pinnedWalletKey, '$a');
        await prefs.set(lastWalletKey, '$b');
        await prefs.set(walletOpeningModeKey, 'pinned');
        final backup = BackupData.parse(
          db,
          await BackupData.capture(source, prefs),
        );
        await prefs.set(walletOpeningModeKey, 'last');
        final categories = (await db.select(db.categories).get()).length;
        expect(await backup.restore(db, prefs, mode: RestoreMode.merge), (
          wallets: 2,
          transactions: 2,
        ));
        expect(storage.values[walletOpeningModeKey], 'last');
        expect(
          await backup.restore(
            db,
            prefs,
            mode: RestoreMode.merge,
            restoreSettingsOnMerge: true,
          ),
          (wallets: 0, transactions: 0),
        );
        final wallets = {
          for (final w in await db.select(db.wallets).get()) w.name: w.id,
        };
        expect(
          wallets.keys,
          containsAll(['Travel', 'Travel (2)', 'New', 'Cash']),
        );
        final imported = wallets['Travel (2)']!;
        expect(storage.values[pinnedWalletKey], '$imported');
        expect(storage.values[lastWalletKey], wallets['Cash'].toString());
        expect(storage.values[walletOpeningModeKey], 'pinned');
        expect(
          (await db.walletsDao.getWalletBalance(imported))!.balanceMinor,
          3750,
        );
        expect(
          (await db.walletsDao.getWalletBalance(
            wallets['Travel']!,
          ))!.balanceMinor,
          150000,
        );
        final rows = await db.select(db.transactions).get();
        expect(
          rows.singleWhere((r) => r.type == TxType.transfer).toWalletId,
          wallets['Cash'],
        );
        expect(
          (await db.select(db.categories).get()),
          hasLength(categories + 1),
        );
        expect(
          (await db.select(db.walletReconciliations).get()).single.walletId,
          imported,
        );
        expect(
          (await db.select(db.budgetWallets).get()).map((r) => r.walletId),
          unorderedEquals([imported, wallets['Cash']]),
        );
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
      },
    );

    test(
      'large backup reports restore progress and keeps every transaction on repeat merge',
      () async {
        final data = jsonDecode(utf8.decode(bytes));
        final tx = data['tables']['transactions'];
        final columns = tx['columns'] as List;
        final rows = tx['rows'] as List;
        for (var i = 2; i <= 1100; i++) {
          final row = List.of(rows.first as List);
          row[columns.indexOf('id')] = i;
          row[columns.indexOf('uuid')] = 'history-$i';
          row[columns.indexOf('note')] = 'Item $i ${'a' * 200}';
          rows.add(row);
        }
        final large = await BackupData.read(db, utf8.encode(jsonEncode(data)));
        final progress = <double>[];
        final counts = await large.restore(
          db,
          prefs,
          mode: RestoreMode.merge,
          onProgress: progress.add,
        );
        expect(counts, (wallets: 0, transactions: 1099));
        expect(progress.last, 1);
        expect(progress, orderedEquals(progress.toList()..sort()));
        expect(progress.where((v) => v > 0 && v < 1).length, greaterThan(3));
        final saved = await BackupData.captureWithCounts(db, prefs);
        expect(saved.counts, (wallets: 2, transactions: 1100));
        final repeated = await BackupData.read(db, saved.bytes);
        expect(await repeated.restore(db, prefs, mode: RestoreMode.merge), (
          wallets: 0,
          transactions: 0,
        ));
      },
    );

    test(
      'merge rejects orphan references even if a local numeric ID matches',
      () async {
        final data = jsonDecode(utf8.decode(bytes));
        data['tables']['wallets']['rows'] = [];
        data['tables']['currencies']['rows'].first[0] = 'ZZZ';
        final broken = BackupData.parse(db, utf8.encode(jsonEncode(data)));
        await expectLater(
          broken.restore(db, prefs, mode: RestoreMode.merge),
          throwsFormatException,
        );
        expect(
          (await db.select(db.currencies).get()).any((c) => c.code == 'ZZZ'),
          isFalse,
        );
        expect(await db.select(db.wallets).get(), hasLength(2));
      },
    );

    test('incomplete data rolls back the whole replacement', () async {
      final data = jsonDecode(utf8.decode(bytes));
      data['tables']['wallets']['rows'] = [];
      final broken = BackupData.parse(db, utf8.encode(jsonEncode(data)));
      await expectLater(broken.restore(db, prefs), throwsA(anything));
      expect(await db.select(db.wallets).get(), hasLength(2));
      expect(storage.values[profileNameKey], 'Other');
      data['schema'] = 100;
      expect(
        () => BackupData.parse(db, utf8.encode(jsonEncode(data))),
        throwsFormatException,
      );
    });

    test('finishes preferences after an interrupted restore', () async {
      storage.fail = true;
      await expectLater(
        BackupData.parse(db, bytes).restore(db, prefs),
        throwsA(isA<PendingRestoreException>()),
      );
      storage.fail = false;
      await BackupData.finishPendingRestore(db, prefs);
      expect(storage.values[profileNameKey], 'Alex');
    });
  });
}
