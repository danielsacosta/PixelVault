import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/engine_gateway.dart';
import 'storage.dart';

/// A secret in the vault: one you hid or one you received. The file itself
/// (the sealed PNG, or the image someone sent you) lives in [VaultStorage].
class VaultItem {
  const VaultItem({
    required this.id,
    required this.format,
    required this.lock,
    required this.mine,
    required this.createdAt,
    this.fingerprint = 0,
    this.opened = false,
  });

  final String id;
  final MediaFormat format;
  final LockType lock;

  /// True if you hid it; false if it reached you from someone else.
  final bool mine;
  final DateTime createdAt;

  /// Cheap content hash, so receiving the same file twice opens the same item.
  final int fingerprint;
  final bool opened;

  VaultItem copyWith({bool? opened}) =>
      VaultItem(id: id, format: format, lock: lock, mine: mine, createdAt: createdAt, fingerprint: fingerprint, opened: opened ?? this.opened);

  Map<String, Object> toJson() => {
    'id': id,
    'format': format.name,
    'lock': lock.name,
    'mine': mine,
    'created': createdAt.millisecondsSinceEpoch,
    'fp': fingerprint,
    'opened': opened,
  };

  static VaultItem fromJson(Map<String, dynamic> j) => VaultItem(
    id: j['id'] as String,
    format: MediaFormat.values.byName(j['format'] as String),
    lock: LockType.values.byName(j['lock'] as String),
    mine: j['mine'] as bool,
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['created'] as int),
    fingerprint: j['fp'] as int? ?? 0,
    opened: j['opened'] as bool? ?? false,
  );
}

/// FNV-1a over the file bytes: identifies a file, not a security measure.
int fingerprintOf(Uint8List bytes) {
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h = ((h ^ b) * 0x01000193) & 0xffffffff;
  }
  return h ^ bytes.length;
}

/// Items loaded at start-up, before the first frame. Overridden in `buildApp`.
final vaultSeedProvider = Provider<List<VaultItem>>((ref) => const []);

/// The vault, newest first. State changes at once; writes to storage are
/// queued in order so the index on disk never goes backwards.
class VaultNotifier extends Notifier<List<VaultItem>> {
  int _seq = 0;
  Future<void> _writes = Future.value();

  VaultStorage get _storage => ref.read(storageProvider);

  @override
  List<VaultItem> build() => ref.read(vaultSeedProvider);

  Future<void> _enqueue(Future<void> Function() write) => _writes = _writes.then((_) => write());

  String _newId() => 'v${DateTime.now().microsecondsSinceEpoch}${++_seq}';

  /// Stores [file] and adds it to the top of the vault.
  Future<VaultItem> add({required MediaFormat format, required LockType lock, required bool mine, required Uint8List file}) async {
    final item = VaultItem(id: _newId(), format: format, lock: lock, mine: mine, createdAt: DateTime.now(), fingerprint: fingerprintOf(file));
    state = [item, ...state];
    final items = state;
    await _enqueue(() async {
      await _storage.writeFile(item.id, file);
      await _storage.writeIndex(items);
    });
    return item;
  }

  VaultItem? byId(String id) => state.where((i) => i.id == id).firstOrNull;

  /// The item that holds exactly this file, if any.
  VaultItem? byFile(Uint8List file) {
    final fp = fingerprintOf(file);
    return state.where((i) => i.fingerprint == fp).firstOrNull;
  }

  /// The stored file of an item, or null if it is gone.
  Future<Uint8List?> fileOf(String id) async {
    await _writes;
    return _storage.readFile(id);
  }

  Future<void> markOpened(String id) {
    if (byId(id)?.opened ?? true) return _writes;
    state = [for (final i in state) i.id == id ? i.copyWith(opened: true) : i];
    final items = state;
    return _enqueue(() => _storage.writeIndex(items));
  }

  Future<void> remove(String id) {
    state = [
      for (final i in state)
        if (i.id != id) i,
    ];
    final items = state;
    return _enqueue(() async {
      await _storage.writeIndex(items);
      await _storage.deleteFile(id);
    });
  }

  /// Resolves when every queued write reached storage.
  Future<void> flush() => _writes;
}

final vaultProvider = NotifierProvider<VaultNotifier, List<VaultItem>>(VaultNotifier.new);
