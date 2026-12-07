import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connections_repository.dart';
import 'settings_repository.dart';
import 'vault_repository.dart';

/// Where the vault and settings live. The app uses [EncryptedStorage] (files
/// sealed with the device vault key); tests and previews use [MemoryStorage].
abstract interface class VaultStorage {
  Future<List<VaultItem>> readIndex();
  Future<void> writeIndex(List<VaultItem> items);
  Future<Uint8List?> readFile(String id);
  Future<void> writeFile(String id, Uint8List file);
  Future<void> deleteFile(String id);
  Future<Settings> readSettings();
  Future<void> writeSettings(Settings settings);
  Future<List<Connection>> readConnections();
  Future<void> writeConnections(List<Connection> connections);
}

/// Nothing leaves memory. Default for widget tests.
class MemoryStorage implements VaultStorage {
  List<VaultItem> _index = const [];
  final _files = <String, Uint8List>{};
  Settings _settings = const Settings();
  List<Connection> _connections = const [];

  @override
  Future<List<VaultItem>> readIndex() async => _index;

  @override
  Future<void> writeIndex(List<VaultItem> items) async => _index = List.unmodifiable(items);

  @override
  Future<Uint8List?> readFile(String id) async => _files[id];

  @override
  Future<void> writeFile(String id, Uint8List file) async => _files[id] = file;

  @override
  Future<void> deleteFile(String id) async => _files.remove(id);

  @override
  Future<Settings> readSettings() async => _settings;

  @override
  Future<void> writeSettings(Settings settings) async => _settings = settings;

  @override
  Future<List<Connection>> readConnections() async => _connections;

  @override
  Future<void> writeConnections(List<Connection> connections) async => _connections = List.unmodifiable(connections);
}

/// Overridden in `buildApp`.
final storageProvider = Provider<VaultStorage>((ref) => MemoryStorage());
