import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../engine/engine_gateway.dart';
import 'connections_repository.dart';
import 'key_store.dart';
import 'settings_repository.dart';
import 'storage.dart';
import 'vault_repository.dart';

/// The vault on disk: one folder in the app's private storage, every file
/// sealed by the engine with the device vault key (spec/03-engine.md § Bóveda).
///
/// ```text
/// vault/index.pv      items (JSON)        vault/<id>.pv   the item's file
/// vault/settings.pv   settings (JSON)  vault/connections.pv   connections (JSON)
/// ```
class EncryptedStorage implements VaultStorage {
  EncryptedStorage._(this._dir, this._engine, this._key);

  final Directory _dir;
  final EngineGateway _engine;
  final Uint8List _key;

  static const _index = 'index';
  static const _settings = 'settings';
  static const _connections = 'connections';

  /// Opens the vault in [root], creating the key on first run. If the files
  /// were sealed with a key this device no longer has (reinstall, restored
  /// backup), they can never be opened again: they are removed and the vault
  /// starts empty.
  static Future<EncryptedStorage> open({required Directory root, required EngineGateway engine, required KeyStore keys}) async {
    final dir = Directory('${root.path}/vault');
    await dir.create(recursive: true);
    var key = await keys.read(KeyName.vault);
    if (key == null) {
      key = engine.vaultNewKey();
      await keys.write(KeyName.vault, key);
    }
    final store = EncryptedStorage._(dir, engine, key);
    try {
      await store._read(_index);
    } on EngineFailure {
      await for (final f in dir.list()) {
        await f.delete();
      }
    }
    return store;
  }

  File _file(String name) => File('${_dir.path}/$name.pv');

  Future<Uint8List?> _read(String name) async {
    final f = _file(name);
    if (!await f.exists()) return null;
    return _engine.vaultOpen(_key, await f.readAsBytes());
  }

  /// Write-then-rename, so a crash never leaves half a file behind.
  Future<void> _write(String name, Uint8List plain) async {
    final blob = await _engine.vaultSeal(_key, plain);
    final tmp = File('${_file(name).path}.tmp');
    await tmp.writeAsBytes(blob, flush: true);
    await tmp.rename(_file(name).path);
  }

  Future<Map<String, dynamic>?> _readJson(String name) async {
    final bytes = await _read(name);
    return bytes == null ? null : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  Future<void> _writeJson(String name, Map<String, Object> json) => _write(name, Uint8List.fromList(utf8.encode(jsonEncode(json))));

  @override
  Future<List<VaultItem>> readIndex() async {
    final j = await _readJson(_index);
    final items = (j?['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>().map(VaultItem.fromJson).toList();
    // An item whose file is missing cannot be revealed: drop it.
    return [
      for (final i in items)
        if (await _file(i.id).exists()) i,
    ];
  }

  @override
  Future<void> writeIndex(List<VaultItem> items) => _writeJson(_index, {
    'v': 1,
    'items': [for (final i in items) i.toJson()],
  });

  @override
  Future<Uint8List?> readFile(String id) async {
    try {
      return await _read(id);
    } on EngineFailure {
      return null;
    }
  }

  @override
  Future<void> writeFile(String id, Uint8List file) => _write(id, file);

  @override
  Future<void> deleteFile(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<Settings> readSettings() async {
    final j = await _readJson(_settings);
    return j == null ? const Settings() : Settings.fromJson(j);
  }

  @override
  Future<void> writeSettings(Settings settings) => _writeJson(_settings, settings.toJson());

  @override
  Future<List<Connection>> readConnections() async {
    final j = await _readJson(_connections);
    return (j?['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>().map(Connection.fromJson).toList();
  }

  @override
  Future<void> writeConnections(List<Connection> connections) => _writeJson(_connections, {
    'v': 1,
    'items': [for (final c in connections) c.toJson()],
  });
}
