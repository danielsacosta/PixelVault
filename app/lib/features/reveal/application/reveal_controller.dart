import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/media_port.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';

enum RevealStatus { loading, needsKey, ready, failed, deleted }

class RevealState {
  const RevealState({this.status = RevealStatus.loading, this.item, this.hint = '', this.data, this.error, this.preview});

  final RevealStatus status;
  final VaultItem? item;
  final String hint;
  final RevealData? data;
  final String? error;

  /// The item's file, to show the photo the secret travels in.
  final Uint8List? preview;

  RevealState copyWith({RevealStatus? status, VaultItem? item, String? hint, RevealData? data, String? error, bool clearError = false}) => RevealState(
    status: status ?? this.status,
    item: item ?? this.item,
    hint: hint ?? this.hint,
    data: data ?? this.data,
    error: clearError ? null : (error ?? this.error),
    preview: preview,
  );
}

/// Opens a vault item: reads its file, inspects the lock, asks for a key if
/// needed, reveals. Also shares or deletes the item.
class RevealController extends Notifier<RevealState> {
  RevealController(this.itemId);

  final String itemId;
  PvImage? _image;

  @override
  RevealState build() {
    final item = ref.read(vaultProvider.notifier).byId(itemId);
    if (item == null) return const RevealState(status: RevealStatus.failed, error: 'No encontramos ese secreto.');
    Future.microtask(_start);
    return RevealState(item: item);
  }

  EngineGateway get _engine => ref.read(engineProvider);

  Future<void> _start() async {
    final engine = _engine;
    final file = await ref.read(vaultProvider.notifier).fileOf(itemId);
    if (!ref.mounted) return;
    if (file == null) {
      state = state.copyWith(status: RevealStatus.failed, error: 'No encontramos ese secreto.');
      return;
    }
    state = RevealState(item: state.item, preview: file);
    try {
      final image = _image = await engine.decodeImage(file);
      if (!ref.mounted) return;
      final info = await engine.inspectImage(image);
      if (!ref.mounted) return;
      if (info.lock == LockType.password) {
        state = state.copyWith(status: RevealStatus.needsKey, hint: info.hint);
      } else {
        await _reveal(null);
      }
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(status: RevealStatus.failed, error: _message(e));
    }
  }

  Future<void> submitKey(String key) => _reveal(key);

  Future<void> _reveal(String? key) async {
    final image = _image;
    if (image == null) return;
    final vault = ref.read(vaultProvider.notifier);
    final connections = ref.read(connectionsProvider.notifier);
    final identity = ref.read(identityProvider);
    try {
      final data = await _engine.revealImage(image, password: key, identity: identity.secret);
      // Opened (and who sent it) are facts about the secret, whether or not
      // the screen is still here.
      await vault.markOpened(itemId);
      final from = data.sender;
      if (from != null) {
        final known = connections.byKey(from.public) != null || sameKey(from.public, identity.public);
        await vault.setSender(itemId, from, known: known);
      }
      if (!ref.mounted) return;
      state = state.copyWith(status: RevealStatus.ready, item: vault.byId(itemId), hint: data.hint, data: data, clearError: true);
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = e.kind == EngineFailureKind.wrongKey
          ? state.copyWith(status: RevealStatus.needsKey, error: 'Esa no es la clave.')
          : state.copyWith(status: RevealStatus.failed, error: _failure(e));
    }
  }

  /// Your own "Solo para" secret: only the recipient's phone holds the key.
  String _failure(EngineFailure e) {
    final item = state.item;
    if (e.kind == EngineFailureKind.notForYou && item != null && item.mine) {
      return 'Lo sellaste para ${item.toName ?? 'otra persona'}. Solo su celular puede abrirlo.';
    }
    return _message(e);
  }

  /// Shares the item's file again (the sealed PNG, or what you received).
  Future<void> share() async {
    final media = ref.read(mediaPortProvider);
    final file = await ref.read(vaultProvider.notifier).fileOf(itemId);
    if (file != null) await media.share(file, name: 'pixelvault-$itemId.png');
  }

  /// Removes the item and its file from the device.
  Future<void> delete() async {
    await ref.read(vaultProvider.notifier).remove(itemId);
    if (!ref.mounted) return;
    state = state.copyWith(status: RevealStatus.deleted);
  }

  static String _message(EngineFailure e) => switch (e.kind) {
    EngineFailureKind.notFound => 'Este archivo no guarda ningún secreto.',
    EngineFailureKind.notForYou => 'Este secreto es para otra persona.',
    EngineFailureKind.corrupted => 'El secreto está demasiado dañado para abrirlo.',
    EngineFailureKind.unsupported => 'Este candado todavía no está disponible.',
    EngineFailureKind.unreadable => 'No podemos abrir ese archivo.',
    _ => 'No se pudo abrir.',
  };
}

final revealControllerProvider = NotifierProvider.autoDispose.family<RevealController, RevealState, String>(RevealController.new);
