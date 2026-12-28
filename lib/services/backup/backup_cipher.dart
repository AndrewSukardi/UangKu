import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart' show listEquals;

import 'backup_data.dart';

Uint8List secureBytes(int count) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
}

/// A distinct file signature for explicitly unlocked exports. Never fall
/// back to plaintext when a password or an encrypted file fails validation.
abstract final class BackupFile {
  static final _plain = ascii.encode('UANGKUP1');

  static bool isLocked(Uint8List file) {
    if (file.length > maxBackupBytes || file.length <= _plain.length) {
      throw const FormatException();
    }
    if (listEquals(Uint8List.sublistView(file, 0, _plain.length), _plain)) {
      return false;
    }
    BackupCipher.validateHeader(file);
    return true;
  }

  static Future<Uint8List> save(Uint8List data, String? password) async {
    if (data.length > maxBackupBytes - 52) {
      throw StateError('Backup exceeds the 32 MB limit.');
    }
    if (password != null) {
      if (password.trim().length < 8) throw ArgumentError('Invalid password');
      return BackupCipher.save(data, password);
    }
    return Uint8List(_plain.length + data.length)
      ..setAll(0, _plain)
      ..setAll(_plain.length, data);
  }

  static Future<Uint8List> open(Uint8List file, String? password) async {
    if (isLocked(file)) {
      if (password == null) throw const FormatException();
      return BackupCipher.open(file, password);
    }
    if (password != null) throw const FormatException();
    return Uint8List.sublistView(file, _plain.length);
  }
}

abstract final class BackupCipher {
  // Version 1 fixes the KDF, salt, nonce and authentication tag sizes.
  static final _header = ascii.encode('UANGKU01');
  static final _cipher = AesGcm.with256bits();

  static Future<SecretKey> _key(String password, List<int> salt) async {
    const rounds = 600000;
    try {
      return await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: rounds,
        bits: 256,
      ).deriveKeyFromPassword(password: password, nonce: salt);
    } on UnsupportedError {
      // Older Android providers may lack native PBKDF2-HMAC-SHA256.
      return Isolate.run(
        () => DartPbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: rounds,
          bits: 256,
        ).deriveKeyFromPassword(password: password, nonce: salt),
      );
    }
  }

  static Future<Uint8List> save(Uint8List bytes, String password) async {
    final salt = secureBytes(16);
    final encrypted = await seal(bytes, await _key(password, salt));
    return (BytesBuilder(copy: false)
          ..add(_header)
          ..add(salt)
          ..add(encrypted))
        .takeBytes();
  }

  static void validateHeader(Uint8List bytes) {
    if (bytes.length < 52 ||
        bytes.length > maxBackupBytes ||
        !listEquals(bytes.sublist(0, 8), _header)) {
      throw const FormatException();
    }
  }

  static Future<Uint8List> open(Uint8List bytes, String password) async {
    validateHeader(bytes);
    return unseal(
      Uint8List.sublistView(bytes, 24),
      await _key(password, bytes.sublist(8, 24)),
    );
  }

  static Future<Uint8List> seal(Uint8List bytes, SecretKey key) async {
    final box = await _cipher.encrypt(bytes, secretKey: key);
    return box.concatenation();
  }

  static Future<Uint8List> unseal(Uint8List bytes, SecretKey key) async {
    final box = SecretBox.fromConcatenation(
      bytes,
      nonceLength: 12,
      macLength: 16,
    );
    return Uint8List.fromList(await _cipher.decrypt(box, secretKey: key));
  }
}
