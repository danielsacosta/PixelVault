import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the vault key outside the app's files: Keychain on iOS, Keystore on
/// Android. Files alone are useless without it.
abstract interface class KeyStore {
  Future<Uint8List?> read();
  Future<void> write(Uint8List key);
}

class MemoryKeyStore implements KeyStore {
  Uint8List? _key;

  @override
  Future<Uint8List?> read() async => _key;

  @override
  Future<void> write(Uint8List key) async => _key = key;
}

/// Platform keystore through flutter_secure_storage. The key never syncs to
/// iCloud and is readable only after the first unlock.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore([this._storage = const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device))]);

  final FlutterSecureStorage _storage;
  static const _name = 'pixelvault.vault-key.v1';

  @override
  Future<Uint8List?> read() async {
    final v = await _storage.read(key: _name);
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(Uint8List key) => _storage.write(key: _name, value: base64Encode(key));
}
