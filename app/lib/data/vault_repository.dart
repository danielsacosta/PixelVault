import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/engine_gateway.dart';
import 'media_port.dart';
import 'storage.dart';

/// A connection request carried by a received secret (its sender card).
enum RequestState { none, pending, accepted, declined }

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
    this.senderName,
    this.senderKey,
    this.verified = false,
    this.toName,
    this.request = RequestState.none,
    this.timeDone = 0,
    this.timeX,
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

  /// Who sent it, from its sender card (known once revealed).
  final String? senderName;
  final Uint8List? senderKey;

  /// True when the engine proved the sender ("Solo para").
  final bool verified;

  /// For your "Solo para" secrets: who it is for.
  final String? toName;
  final RequestState request;

  /// "Tiempo": squarings already done on this phone, and where they got to.
  /// Opening resumes from here.
  final int timeDone;
  final Uint8List? timeX;

  VaultItem copyWith({bool? opened, String? senderName, Uint8List? senderKey, bool? verified, RequestState? request, int? timeDone, Uint8List? timeX}) =>
      VaultItem(
        id: id,
        format: format,
        lock: lock,
        mine: mine,
        createdAt: createdAt,
        fingerprint: fingerprint,
        opened: opened ?? this.opened,
        senderName: senderName ?? this.senderName,
        senderKey: senderKey ?? this.senderKey,
        verified: verified ?? this.verified,
        toName: toName,
        request: request ?? this.request,
        timeDone: timeDone ?? this.timeDone,
        timeX: timeX ?? this.timeX,
      );

  Map<String, Object> toJson() => {
    'id': id,
    'format': format.name,
    'lock': lock.name,
    'mine': mine,
    'created': createdAt.millisecondsSinceEpoch,
    'fp': fingerprint,
    'opened': opened,
    'from': ?senderName,
    if (senderKey != null) 'fromKey': base64Encode(senderKey!),
    'verified': verified,
    'to': ?toName,
    'request': request.name,
    if (timeDone > 0) 'timeDone': timeDone,
    if (timeX != null) 'timeX': base64Encode(timeX!),
  };

  static VaultItem fromJson(Map<String, dynamic> j) => VaultItem(
    id: j['id'] as String,
    format: MediaFormat.values.byName(j['format'] as String),
    lock: LockType.values.byName(j['lock'] as String),
    mine: j['mine'] as bool,
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['created'] as int),
    fingerprint: j['fp'] as int? ?? 0,
    opened: j['opened'] as bool? ?? false,
    senderName: j['from'] as String?,
    senderKey: j['fromKey'] == null ? null : base64Decode(j['fromKey'] as String),
    verified: j['verified'] as bool? ?? false,
    toName: j['to'] as String?,
    request: RequestState.values.asNameMap()[j['request']] ?? RequestState.none,
    timeDone: j['timeDone'] as int? ?? 0,
    timeX: j['timeX'] == null ? null : base64Decode(j['timeX'] as String),
  );

  /// The name this item's file is shared and saved with.
  String get fileName => 'pixelvault-$id.${extensionOf(format)}';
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
  Future<VaultItem> add({required MediaFormat format, required LockType lock, required bool mine, required Uint8List file, String? toName}) async {
    final item = VaultItem(id: _newId(), format: format, lock: lock, mine: mine, createdAt: DateTime.now(), fingerprint: fingerprintOf(file), toName: toName);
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
    return _update(id, (i) => i.copyWith(opened: true));
  }

  Future<void> _update(String id, VaultItem Function(VaultItem) change) {
    state = [for (final i in state) i.id == id ? change(i) : i];
    final items = state;
    return _enqueue(() => _storage.writeIndex(items));
  }

  /// Records who sent [id]. A card from someone new becomes a pending request.
  Future<void> setSender(String id, SenderCard card, {required bool known}) {
    final item = byId(id);
    if (item == null) return _writes;
    final request = known || item.mine
        ? item.request
        : item.request == RequestState.none
        ? RequestState.pending
        : item.request;
    return _update(id, (i) => i.copyWith(senderName: card.name, senderKey: card.public, verified: card.verified, request: request));
  }

  /// Records how far opening a "Tiempo" secret got, so it resumes there.
  Future<void> setTimeProgress(String id, int done, Uint8List x) => _update(id, (i) => i.copyWith(timeDone: done, timeX: x));

  Future<void> setRequest(String id, RequestState request) => _update(id, (i) => i.copyWith(request: request));

  /// Received secrets whose sender asks to connect.
  List<VaultItem> get pendingRequests => [
    for (final i in state)
      if (i.request == RequestState.pending) i,
  ];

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
