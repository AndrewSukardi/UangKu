import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import 'backup_data.dart';
import 'backup_cipher.dart';

const backupFiles = MethodChannel('com.andrew.uangku/backups');

final connectDriveProvider = Provider<Future<DriveBackups?> Function()>(
  (ref) => DriveBackups.connect,
);

enum DriveStep { signIn, authorize, lookup, download, upload }

enum DriveIssue {
  configuration,
  oauthClient,
  noCredential,
  signIn,
  authorization,
  apiDisabled,
  permission,
  session,
  storage,
  busy,
  network,
  request,
}

class DriveUnavailable implements Exception {
  const DriveUnavailable(
    this.step,
    this.issue, {
    this.status,
    this.signInCode,
    this.providerStatus,
  });

  final DriveStep step;
  final DriveIssue issue;
  final int? status;
  final GoogleSignInExceptionCode? signInCode;
  final int? providerStatus;

  // Never display raw Google errors, which can include account or file data.
  String get diagnostic => [
    step.name,
    ?status?.toString(),
    ?signInCode?.name,
    ?providerStatus?.toString(),
    if (status != null ||
        issue == DriveIssue.noCredential ||
        issue == DriveIssue.oauthClient)
      issue.name,
  ].join('-');

  // Credential Manager can put the only useful status in the description
  // of an unknownError. Keep just its numeric prefix, never the raw message.
  static final _providerStatus = RegExp(
    r'^(?:No credential available:\s*|SDK reported an exception:\s*|Authorization failed:\s*)?(?:\[(\d{1,5})\]|(\d{1,5}):)',
  );

  factory DriveUnavailable.fromGoogle(DriveStep step, GoogleSignInException e) {
    final description = e.description?.trim() ?? '';
    final match = _providerStatus.firstMatch(description);
    final code = int.tryParse(match?.group(1) ?? match?.group(2) ?? '');
    final message = description.toLowerCase();
    final consoleError =
        code == 28444 ||
        message.contains('developer console is not set up correctly');
    final noCredential =
        message.startsWith('no credential available') ||
        message.startsWith('authenticate returned no credential');
    final DriveIssue issue;
    if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
        (step == DriveStep.signIn && consoleError)) {
      issue = DriveIssue.oauthClient;
    } else if (step == DriveStep.signIn) {
      issue = noCredential ? DriveIssue.noCredential : DriveIssue.signIn;
    } else {
      issue = DriveIssue.authorization;
    }
    return DriveUnavailable(
      step,
      issue,
      signInCode: e.code,
      providerStatus: code,
    );
  }

  factory DriveUnavailable.fromApi(
    DriveStep step,
    drive.DetailedApiRequestError e,
  ) {
    // Google returns both legacy errors[].reason and newer ErrorInfo details.
    final reasons = {for (final detail in e.errors) ?detail.reason};
    if (e.jsonResponse?['error'] case {'details': List details}) {
      for (final detail in details) {
        if (detail case {'reason': String reason}) reasons.add(reason);
      }
    }
    final issue = switch (e.status ?? 0) {
      401 => DriveIssue.session,
      _
          when reasons.contains('accessNotConfigured') ||
              reasons.contains('SERVICE_DISABLED') =>
        DriveIssue.apiDisabled,
      _ when reasons.contains('storageQuotaExceeded') => DriveIssue.storage,
      429 || >= 500 => DriveIssue.busy,
      _
          when reasons.contains('rateLimitExceeded') ||
              reasons.contains('userRateLimitExceeded') =>
        DriveIssue.busy,
      _
          when reasons.contains('insufficientPermissions') ||
              reasons.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT') =>
        DriveIssue.permission,
      _ => DriveIssue.request,
    };
    return DriveUnavailable(step, issue, status: e.status);
  }
}

typedef DriveBackup = ({String id, DateTime modified, int size, bool locked});

class DriveBackups {
  DriveBackups(this.email, this._client, {this.refreshAuthorization});

  final String email;
  final http.Client _client;
  final Future<bool> Function()? refreshAuthorization;
  late final _files = drive.DriveApi(_client).files;
  static const _name = 'UangKu.uangku';
  static const _scopes = [drive.DriveApi.driveAppdataScope];
  static Future<void>? _initialization;

  static Future<void> _initialize() async {
    // The Android OAuth registration is matched by package and certificate.
    // Only the separate Web application client ID belongs in serverClientId.
    const webId = String.fromEnvironment(
      'GOOGLE_WEB_CLIENT_ID',
      defaultValue:
          '750069593227-0msppkbr756jdtojsn6dkas01bqaudfh.apps.googleusercontent.com',
    );
    if (Platform.isAndroid && webId.isNotEmpty) {
      return GoogleSignIn.instance.initialize(serverClientId: webId);
    }
    if (Platform.isIOS &&
        await backupFiles.invokeMethod<bool>('hasGoogleClient') == true) {
      return GoogleSignIn.instance.initialize();
    }
    throw const DriveUnavailable(DriveStep.signIn, DriveIssue.configuration);
  }

  static Future<DriveBackups?> connect() async {
    var step = DriveStep.signIn;
    try {
      await (_initialization ??= _initialize());
      final google = GoogleSignIn.instance;
      // Always let the user choose which account owns this backup.
      await google.signOut();
      final user = await google.authenticate(scopeHint: _scopes);
      step = DriveStep.authorize;
      final authorization = user.authorizationClient;
      final headers = await authorization.authorizationHeaders(
        _scopes,
        promptIfNecessary: true,
      );
      if (headers == null) return null;
      final client = _GoogleClient(headers);
      return DriveBackups(
        user.email,
        client,
        refreshAuthorization: () async {
          final bearer = client.headers['Authorization'];
          if (bearer == null || !bearer.startsWith('Bearer ')) return false;
          await authorization.clearAuthorizationToken(
            accessToken: bearer.substring(7),
          );
          // Stay on the selected account and never open a second consent prompt.
          final refreshed = await authorization.authorizationHeaders(_scopes);
          if (refreshed == null) return false;
          client.headers = refreshed;
          return true;
        },
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw DriveUnavailable.fromGoogle(step, e);
    }
  }

  void close() => _client.close();

  Future<T> _request<T>(DriveStep step, Future<T> Function() operation) async {
    const timeout = Duration(minutes: 2);
    try {
      try {
        return await operation().timeout(timeout);
      } on drive.DetailedApiRequestError catch (e) {
        // Retry reads once. Replaying a write could create a duplicate backup.
        final refresh = refreshAuthorization;
        if (e.status != 401 ||
            step == DriveStep.upload ||
            refresh == null ||
            !await refresh().timeout(timeout)) {
          rethrow;
        }
        return await operation().timeout(timeout);
      }
    } on GoogleSignInException catch (e) {
      throw DriveUnavailable.fromGoogle(DriveStep.authorize, e);
    } on drive.DetailedApiRequestError catch (e) {
      throw DriveUnavailable.fromApi(step, e);
    } on drive.ApiRequestError {
      throw DriveUnavailable(step, DriveIssue.request);
    } on http.ClientException {
      throw DriveUnavailable(step, DriveIssue.network);
    } on IOException {
      throw DriveUnavailable(step, DriveIssue.network);
    } on TimeoutException {
      throw DriveUnavailable(step, DriveIssue.network);
    }
  }

  Future<DriveBackup?> latest() => _request(DriveStep.lookup, () async {
    String? token;
    do {
      final result = await _files.list(
        spaces: 'appDataFolder',
        q: "name = '$_name' and trashed = false",
        orderBy: 'modifiedTime desc',
        pageSize: 1,
        pageToken: token,
        $fields: 'nextPageToken,files(id,modifiedTime,size,appProperties)',
      );
      final file = result.files?.firstOrNull;
      if (file != null) {
        final size = int.tryParse(file.size ?? '');
        if (size == null || file.id == null || file.modifiedTime == null) {
          throw const FormatException();
        }
        return (
          id: file.id!,
          // All backups written before this property existed require a password.
          locked: file.appProperties?['uangkuLock'] != 'none',
          modified: file.modifiedTime!.toLocal(),
          size: size,
        );
      }
      token = result.nextPageToken;
    } while (token != null);
    return null;
  });

  Future<Uint8List> download(DriveBackup backup) =>
      _request(DriveStep.download, () async {
        if (backup.size > maxBackupBytes) {
          throw StateError('Backup exceeds the 32 MB limit.');
        }
        final media =
            await _files.get(
                  backup.id,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in media.stream) {
          if (bytes.length + chunk.length > backup.size) {
            throw const FormatException();
          }
          bytes.add(chunk);
        }
        if (bytes.length != backup.size) throw const FormatException();
        return bytes.takeBytes();
      });

  Future<void> save(Uint8List bytes, {required DriveBackup? existing}) async {
    if (bytes.length > maxBackupBytes) {
      throw StateError('Backup exceeds the 32 MB limit.');
    }
    final properties = {
      'uangkuLock': BackupFile.isLocked(bytes) ? 'password' : 'none',
    };
    final media = drive.Media(Stream.value(bytes), bytes.length);
    await _request(DriveStep.upload, () async {
      if (existing == null) {
        await _files.create(
          drive.File(
            name: _name,
            parents: ['appDataFolder'],
            appProperties: properties,
          ),
          uploadMedia: media,
          uploadOptions: drive.UploadOptions.resumable,
        );
      } else {
        await _files.update(
          drive.File(appProperties: properties),
          existing.id,
          uploadMedia: media,
          uploadOptions: drive.UploadOptions.resumable,
        );
      }
    });
  }
}

class _GoogleClient extends http.BaseClient {
  _GoogleClient(this.headers);
  Map<String, String> headers;
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(headers);
    return _client.send(request);
  }

  @override
  void close() => _client.close();
}
