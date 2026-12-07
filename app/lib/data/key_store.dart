import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secrets kept by the keystore, never in the app's files.
enum KeyName {
  /// Seals every vault file (32 random bytes).
  vault('pixelvault.vault-key.v1'),

  /// This phone's X25519 identity secret.
  identity('pixelvault.identity.v1');

  const KeyName(this.storageKey);
  final String storageKey;
}

/// Keeps keys outside the app's files: Keychain on iOS, Keystore on Android.
/// Files alone are useless without them.
abstract interface class KeyStore {
  Future<Uint8List?> read(KeyName name);
  Future<void> write(KeyName name, Uint8List key);
}

class MemoryKeyStore implements KeyStore {
  final _keys = <KeyName, Uint8List>{};

  @override
  Future<Uint8List?> read(KeyName name) async => _keys[name];

  @override
  Future<void> write(KeyName name, Uint8List key) async => _keys[name] = key;
}

/// Platform keystore through flutter_secure_storage. Keys never sync to
/// iCloud and are readable only after the first unlock.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore([this._storage = const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device))]);

  final FlutterSecureStorage _storage;

  @override
  Future<Uint8List?> read(KeyName name) async {
    final v = await _storage.read(key: name.storageKey);
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(KeyName name, Uint8List key) => _storage.write(key: name.storageKey, value: base64Encode(key));
}
