import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/media_port.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';

enum RevealStatus { loading, needsKey, ready, failed, deleted }

class RevealState {
  const RevealState({this.status = RevealStatus.loading, this.item, this.hint = '', this.data, this.error});

  final RevealStatus status;
  final VaultItem? item;
  final String hint;
  final RevealData? data;
  final String? error;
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
      state = RevealState(status: RevealStatus.failed, item: state.item, error: 'No encontramos ese secreto.');
      return;
    }
    try {
      final image = _image = await engine.decodeImage(file);
      if (!ref.mounted) return;
      final info = await engine.inspectImage(image);
      if (!ref.mounted) return;
      if (info.lock == LockType.password) {
        state = RevealState(status: RevealStatus.needsKey, item: state.item, hint: info.hint);
      } else {
        await _reveal(null);
      }
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = RevealState(status: RevealStatus.failed, item: state.item, error: _message(e));
    }
  }

  Future<void> submitKey(String key) => _reveal(key);

  Future<void> _reveal(String? key) async {
    final image = _image;
    if (image == null) return;
    final vault = ref.read(vaultProvider.notifier);
    try {
      final data = await _engine.revealImage(image, password: key);
      // Opened is a fact about the secret, whether or not the screen is still here.
      await vault.markOpened(itemId);
      if (!ref.mounted) return;
      state = RevealState(status: RevealStatus.ready, item: state.item, hint: data.hint, data: data);
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = e.kind == EngineFailureKind.wrongKey
          ? RevealState(status: RevealStatus.needsKey, item: state.item, hint: state.hint, error: 'Esa no es la clave.')
          : RevealState(status: RevealStatus.failed, item: state.item, error: _message(e));
    }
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
    state = RevealState(status: RevealStatus.deleted, item: state.item);
  }

  static String _message(EngineFailure e) => switch (e.kind) {
    EngineFailureKind.notFound => 'Este archivo no guarda ningún secreto.',
    EngineFailureKind.corrupted => 'El secreto está demasiado dañado para abrirlo.',
    EngineFailureKind.unsupported => 'Este candado todavía no está disponible.',
    EngineFailureKind.unreadable => 'No podemos abrir ese archivo.',
    _ => 'No se pudo abrir.',
  };
}

final revealControllerProvider = NotifierProvider.autoDispose.family<RevealController, RevealState, String>(RevealController.new);
