import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show listEquals;

import 'backup_cipher.dart';
import 'backup_data.dart';

bool _privateAddress(InternetAddress address) {
  final ip = address.rawAddress;
  return ip.length == 4 &&
      (ip[0] == 10 ||
          (ip[0] == 172 && ip[1] >= 16 && ip[1] <= 31) ||
          (ip[0] == 192 && ip[1] == 168));
}

class PhoneTransfer {
  PhoneTransfer._(this._server, this._payload, this._ticket, this.code) {
    _server.listen(_send, onError: (_) => close());
    _expiry = Timer(const Duration(minutes: 2), close);
  }

  final ServerSocket _server;
  final Uint8List _payload;
  final Uint8List _ticket;
  final String code;
  final _done = Completer<bool>();
  final _clients = <Socket>{};
  Timer? _expiry;
  bool _claimed = false;
  Future<bool> get sent => _done.future;

  static Future<PhoneTransfer> start(Uint8List data) async {
    final networks = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final addresses = [
      for (final network in networks)
        if (network.name.startsWith('wlan') || network.name == 'en0')
          ...network.addresses.where(_privateAddress),
    ];
    if (addresses.isEmpty) throw const SocketException('No local network');
    return bind(addresses.first, data);
  }

  static Future<PhoneTransfer> bind(
    InternetAddress address,
    Uint8List data,
  ) async {
    // The ticket authorizes one download. The independent encryption key
    // stays in the QR code and never travels over the socket.
    final ticket = secureBytes(16);
    final key = secureBytes(32);
    final payload = await BackupCipher.seal(data, SecretKey(key));
    final server = await ServerSocket.bind(address, 0);
    final code =
        'uangku:1:${address.address}:${server.port}:${base64UrlEncode(ticket)}:${base64UrlEncode(key)}';
    return PhoneTransfer._(server, payload, ticket, code);
  }

  Future<void> _send(Socket socket) async {
    if (_done.isCompleted || _claimed || _clients.length >= 4) {
      socket.destroy();
      return;
    }
    _clients.add(socket);
    final timeout = Timer(const Duration(seconds: 8), socket.destroy);
    var accepted = false;
    try {
      final request = BytesBuilder();
      await for (final bytes in socket) {
        request.add(bytes);
        if (request.length < 16) continue;
        if (_claimed ||
            _done.isCompleted ||
            !listEquals(request.takeBytes(), _ticket)) {
          return;
        }
        _claimed = accepted = true;
        timeout.cancel();
        socket.add(_payload);
        await socket.flush().timeout(const Duration(seconds: 60));
        await socket.close();
        close(success: true);
        return;
      }
    } catch (_) {
      if (accepted) close();
    } finally {
      timeout.cancel();
      _clients.remove(socket);
      socket.destroy();
    }
  }

  void close({bool success = false}) {
    if (_done.isCompleted) return;
    _done.complete(success);
    _expiry?.cancel();
    _server.close();
    for (final client in _clients) {
      client.destroy();
    }
  }

  static Future<Uint8List> receive(
    String code, {
    bool allowLoopback = false,
  }) async {
    final parts = code.split(':');
    if (parts.length != 6 || parts[0] != 'uangku' || parts[1] != '1') {
      throw const FormatException();
    }
    final host = InternetAddress.tryParse(parts[2]);
    final port = int.tryParse(parts[3]);
    final ticket = base64Url.decode(parts[4]);
    final key = base64Url.decode(parts[5]);
    if (host == null ||
        !(_privateAddress(host) || allowLoopback && host.isLoopback) ||
        port == null ||
        port < 1024 ||
        port > 65535 ||
        ticket.length != 16 ||
        key.length != 32) {
      throw const FormatException();
    }
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 10),
    );
    final timeout = Timer(const Duration(seconds: 60), socket.destroy);
    try {
      socket.add(ticket);
      await socket.flush();
      final data = BytesBuilder(copy: false);
      await for (final bytes in socket) {
        if (data.length + bytes.length > maxBackupBytes) {
          throw const FormatException();
        }
        data.add(bytes);
      }
      return await BackupCipher.unseal(data.takeBytes(), SecretKey(key));
    } finally {
      timeout.cancel();
      socket.destroy();
    }
  }
}
