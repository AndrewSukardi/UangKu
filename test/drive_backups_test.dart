import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/settings/backup_page.dart';
import 'package:UangKu/services/backup/backup_cipher.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/services/backup/drive_backups.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

http.Response _list(int? size, {bool plain = false}) => http.Response(
  jsonEncode({
    'files': [
      if (size != null)
        {
          'id': 'saved',
          if (plain) 'appProperties': {'uangkuLock': 'none'},
          'modifiedTime': '2026-12-27T11:30:00Z',
          'size': '$size',
        },
    ],
  }),
  200,
  headers: {'content-type': 'application/json'},
);

http.Response _media(List<int> bytes) => http.Response.bytes(
  bytes,
  200,
  headers: {'content-type': 'application/octet-stream'},
);

http.Response _rejected(int code, {String? reason, String? detail}) =>
    http.Response(
      jsonEncode({
        'error': {
          'code': code,
          'message': 'private@example.org',
          if (reason != null)
            'errors': [
              {'reason': reason},
            ],
          if (detail != null)
            'details': [
              {'reason': detail},
            ],
        },
      }),
      code,
      headers: {'content-type': 'application/json'},
    );

void main() {
  setUpAll(() => initializeDateFormatting());
  testWidgets(
    'Drive setup waits for lookup and cancellation discards late results',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 720);
      addTearDown(tester.view.reset);
      final lookup = Completer<http.Response>();
      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectDriveProvider.overrideWithValue(() async {
              attempts++;
              return DriveBackups(
                'user@example.org',
                MockClient((request) async {
                  expect(request.method, 'GET');
                  return attempts == 1 ? await lookup.future : _list(140);
                }),
              );
            }),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const BackupPage()),
        ),
      );
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(find.byType(Switch).last);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save to Google Drive'));
      await tester.tap(find.text('Save to Google Drive'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Setting up cloud storage…'), findsOneWidget);
      expect(find.text('Cloud storage ready'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      await tap('Cancel');
      lookup.complete(_list(null));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await tap('Save to Google Drive');
      expect(find.text('Cloud storage ready'), findsOneWidget);
      await tap('Done');
      expect(find.byType(Dialog), findsNothing);
      await tap('Save to Google Drive');
      expect(find.textContaining('This will replace'), findsOneWidget);
      expect(find.text('Back up now'), findsOneWidget);
      await tap('Done');
      expect(find.byType(Dialog), findsNothing);
      expect(attempts, 3);
    },
  );

  testWidgets(
    'Drive restore reads an unlocked backup after preview and still requires confirmation',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late Uint8List bytes;
      var downloads = 0;
      final scope = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          connectDriveProvider.overrideWithValue(
            () async => DriveBackups(
              'test@example.org',
              MockClient((request) async {
                if (request.url.path.endsWith('/files')) {
                  expect(
                    request.url.queryParameters['fields'],
                    contains('appProperties'),
                  );
                  return _list(bytes.length, plain: true);
                }
                downloads++;
                return _media(bytes);
              }),
            ),
          ),
        ],
      );
      addTearDown(scope.dispose);
      await tester.runAsync(() async {
        await db.walletsDao.addWallet(
          name: 'Plain',
          type: WalletType.cash,
          currency: 'IDR',
        );
        bytes = await BackupFile.save(
          await BackupData.capture(
            db,
            scope.read(appPreferencesProvider.notifier),
          ),
          null,
        );
        await db.delete(db.wallets).go();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const BackupPage.restore(allowMerge: true),
          ),
        ),
      );
      await tester.tap(find.text('Restore from Google Drive'));
      await tester.pumpAndSettle();
      expect(downloads, 0);
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();
      expect(downloads, 1);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Merge data'), findsOneWidget);
      expect(await db.select(db.wallets).get(), isEmpty);
      await tester.tap(find.text('Merge data'));
      await tester.pumpAndSettle();
      expect((await db.select(db.wallets).getSingle()).name, 'Plain');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Android sign-in diagnostics only retain recognized codes', () {
    for (final (description, issue, diagnostic) in [
      (
        '[28444] Developer console is not set up correctly.',
        DriveIssue.oauthClient,
        'signIn-unknownError-28444-oauthClient',
      ),
      (
        'No credential available: private@example.org',
        DriveIssue.noCredential,
        'signIn-unknownError-noCredential',
      ),
      (
        '[12345] private@example.org',
        DriveIssue.signIn,
        'signIn-unknownError-12345',
      ),
      ('private@example.org 12345', DriveIssue.signIn, 'signIn-unknownError'),
      (null, DriveIssue.signIn, 'signIn-unknownError'),
    ]) {
      final failure = DriveUnavailable.fromGoogle(
        DriveStep.signIn,
        GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: description,
          details: 'private@example.org',
        ),
      );
      expect(failure.issue, issue);
      expect(failure.diagnostic, diagnostic);
    }
  });

  test('Drive retries a rejected read once with refreshed access', () async {
    for (final stillRejected in [false, true]) {
      var reads = 0;
      var refreshes = 0;
      final drive = DriveBackups(
        'test@example.org',
        MockClient((request) async {
          reads++;
          return reads == 1 || stillRejected ? _rejected(401) : _list(42);
        }),
        refreshAuthorization: () async {
          refreshes++;
          return true;
        },
      );
      addTearDown(drive.close);
      if (stillRejected) {
        await expectLater(
          drive.latest(),
          throwsA(
            isA<DriveUnavailable>().having(
              (e) => e.diagnostic,
              'code',
              'lookup-401-session',
            ),
          ),
        );
      } else {
        expect((await drive.latest())?.size, 42);
      }
      expect(reads, 2);
      expect(refreshes, 1);
    }
  });

  test('Drive does not replay a rejected upload', () async {
    var writes = 0;
    final drive = DriveBackups(
      'test@example.org',
      MockClient((request) async {
        if (request.method == 'GET') return _list(null);
        writes++;
        return _rejected(401);
      }),
      refreshAuthorization: () async => fail('Unexpected upload retry'),
    );
    addTearDown(drive.close);
    await expectLater(
      drive.save(await BackupFile.save(Uint8List(16), null), existing: null),
      throwsA(
        isA<DriveUnavailable>().having(
          (e) => e.diagnostic,
          'code',
          'upload-401-session',
        ),
      ),
    );
    expect(writes, 1);
  });

  test(
    'Drive distinguishes permission, quota, service and network errors',
    () async {
      for (final (response, issue) in [
        (_rejected(403, reason: 'accessNotConfigured'), DriveIssue.apiDisabled),
        (
          _rejected(403, reason: 'insufficientPermissions'),
          DriveIssue.permission,
        ),
        (
          _rejected(403, detail: 'ACCESS_TOKEN_SCOPE_INSUFFICIENT'),
          DriveIssue.permission,
        ),
        (_rejected(403, reason: 'storageQuotaExceeded'), DriveIssue.storage),
        (_rejected(403, reason: 'rateLimitExceeded'), DriveIssue.busy),
        (_rejected(403), DriveIssue.request),
        (_rejected(503), DriveIssue.busy),
        (null, DriveIssue.network),
      ]) {
        final drive = DriveBackups(
          'test@example.org',
          MockClient(
            (_) async => response ?? (throw http.ClientException('offline')),
          ),
          refreshAuthorization: () async => fail('Only refresh on 401'),
        );
        addTearDown(drive.close);
        await expectLater(
          drive.latest(),
          throwsA(
            isA<DriveUnavailable>()
                .having((e) => e.issue, 'issue', issue)
                .having((e) => e.step, 'step', DriveStep.lookup),
          ),
        );
      }
    },
  );

  testWidgets(
    'consent failure and a disabled Drive API show separate safe codes',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectDriveProvider.overrideWithValue(() async {
              if (attempts++ == 0) {
                throw DriveUnavailable.fromGoogle(
                  DriveStep.authorize,
                  const GoogleSignInException(
                    code: GoogleSignInExceptionCode.unknownError,
                    description: 'private@example.org',
                  ),
                );
              }
              return DriveBackups(
                'private@example.org',
                MockClient(
                  (_) async => _rejected(403, detail: 'SERVICE_DISABLED'),
                ),
              );
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const BackupPage.restore(),
          ),
        ),
      );
      for (final code in ['authorize-unknownError', 'lookup-403-apiDisabled']) {
        await tester.tap(find.text('Restore from Google Drive'));
        await tester.pumpAndSettle();
        expect(find.textContaining(code), findsOneWidget);
        expect(find.textContaining('private@example.org'), findsNothing);
      }
    },
  );

  testWidgets(
    'cancelled sign-in and invalid files allow another restore attempt',
    (tester) async {
      var attempts = 0;
      var opened = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        backupFiles,
        (call) async {
          expect(call.method, 'open');
          opened++;
          if (opened == 1) return {'bytes': Uint8List(20)};
          return null;
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectDriveProvider.overrideWithValue(() async {
              attempts++;
              if (attempts == 1) return null;
              throw const DriveUnavailable(
                DriveStep.signIn,
                DriveIssue.configuration,
              );
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const BackupPage.restore(),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Restore from Google Drive');
      expect(find.byType(Dialog), findsNothing);
      await tap('Restore from Google Drive');
      expect(
        find.textContaining('Google Drive is not configured'),
        findsOneWidget,
      );
      await tap('Upload backup file');
      expect(find.textContaining('invalid or incompatible'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Backup found'), findsNothing);
      await tap('Upload backup file');
      expect(opened, 2);
      expect(find.textContaining('invalid or incompatible'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'Drive retries with a new account and waits for approval before download',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var attempts = 0;
      var downloads = 0;
      late Uint8List file;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          connectDriveProvider.overrideWithValue(() async {
            attempts++;
            return DriveBackups(
              'account$attempts@example.org',
              MockClient((request) async {
                if (request.url.path.endsWith('/files')) {
                  expect(
                    request.url.queryParameters['spaces'],
                    'appDataFolder',
                  );
                  expect(
                    request.url.queryParameters['orderBy'],
                    'modifiedTime desc',
                  );
                  return _list(attempts == 1 ? null : file.length);
                }
                expect(request.url.path, endsWith('/files/saved'));
                expect(request.url.queryParameters['alt'], 'media');
                downloads++;
                return _media(file);
              }),
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      const password = 'backup test password';
      file = (await tester.runAsync(() async {
        await db.walletsDao.addWallet(
          name: 'Cloud',
          type: WalletType.cash,
          currency: 'IDR',
        );
        final plain = await BackupData.capture(
          db,
          container.read(appPreferencesProvider.notifier),
        );
        return BackupCipher.save(plain, password);
      }))!;
      await db.delete(db.wallets).go();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const BackupPage.restore(allowMerge: true),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Restore from Google Drive');
      expect(find.text('No backup found'), findsOneWidget);
      await tap('Try another account');
      expect(find.text('Backup found'), findsOneWidget);
      expect(find.text('Google Drive · account2@example.org'), findsOneWidget);
      expect(find.text('Last backup'), findsOneWidget);
      expect(find.text('Backup size'), findsOneWidget);
      await tap('Skip for now');
      expect(downloads, 0);
      await tap('Restore from Google Drive');
      await tap('Restore backup');
      expect(downloads, 0);
      await tester.enterText(find.byType(TextField), password);
      await tester.pump();
      await tap('Continue');
      expect(downloads, 1);
      expect(find.text('Merge data'), findsOneWidget);
      expect((await db.select(db.wallets).get()), isEmpty);
      await tap('Merge data');
      expect(find.text('Merge complete'), findsOneWidget);
      expect((await db.select(db.wallets).getSingle()).name, 'Cloud');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'Drive creates the private backup once and updates it on later saves',
    () async {
      final bytes = await BackupFile.save(
        Uint8List.fromList([1, 2, 3, 4]),
        null,
      );
      var uploads = 0;
      final drive = DriveBackups(
        'test@example.org',
        MockClient((request) async {
          if (request.method == 'GET') {
            return _list(uploads == 0 ? null : bytes.length);
          }
          if (request.method == 'PUT') {
            expect(request.bodyBytes, bytes);
            uploads++;
            return http.Response(
              '{"id":"saved"}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          expect(request.url.queryParameters['uploadType'], 'resumable');
          expect(
            jsonDecode(request.body)['appProperties']['uangkuLock'],
            'none',
          );
          if (uploads == 0) {
            expect(request.method, 'POST');
            expect(jsonDecode(request.body)['parents'], ['appDataFolder']);
          } else {
            expect(request.method, 'PATCH');
            expect(request.url.path, endsWith('/files/saved'));
          }
          return http.Response(
            '',
            200,
            headers: {'location': 'https://www.googleapis.com/upload/session'},
          );
        }),
      );
      addTearDown(drive.close);
      await drive.save(bytes, existing: await drive.latest());
      await drive.save(bytes, existing: await drive.latest());
      expect(uploads, 2);
    },
  );

  test('Drive rejects oversized and incomplete downloads', () async {
    final drive = DriveBackups(
      'test@example.org',
      MockClient((_) async => _media([1, 2])),
    );
    addTearDown(drive.close);
    for (final size in [1, 3, maxBackupBytes + 1]) {
      await expectLater(
        drive.download((
          id: 'saved',
          modified: DateTime(2026),
          size: size,
          locked: true,
        )),
        size > maxBackupBytes ? throwsStateError : throwsFormatException,
      );
    }
  });
}
