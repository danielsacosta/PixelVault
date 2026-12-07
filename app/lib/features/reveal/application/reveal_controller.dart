import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';

enum RevealStatus { loading, needsKey, ready, failed }

class RevealState {
  const RevealState({this.status = RevealStatus.loading, this.item, this.hint = '', this.data, this.error});

  final RevealStatus status;
  final VaultItem? item;
  final String hint;
  final RevealData? data;
  final String? error;

  RevealState copyWith({RevealStatus? status, String? hint, RevealData? data, String? error}) =>
      RevealState(status: status ?? this.status, item: item, hint: hint ?? this.hint, data: data ?? this.data, error: error);
}

/// Opens a vault item: inspects the lock, asks for a key if needed, reveals.
class RevealController extends Notifier<RevealState> {
  RevealController(this.itemId);

  final String itemId;

  @override
  RevealState build() {
    final item = ref.read(vaultProvider.notifier).byId(itemId);
    if (item == null) return const RevealState(status: RevealStatus.failed, error: 'No encontramos ese secreto.');
    Future.microtask(_start);
    return RevealState(item: item);
  }

  Future<void> _start() async {
    final engine = ref.read(engineProvider);
    try {
      final info = await engine.inspectImage(state.item!.image);
      if (info.lock == LockType.password) {
        state = RevealState(status: RevealStatus.needsKey, item: state.item, hint: info.hint);
      } else {
        await _reveal(null);
      }
    } on EngineFailure catch (e) {
      state = RevealState(status: RevealStatus.failed, item: state.item, error: _message(e));
    }
  }

  Future<void> submitKey(String key) => _reveal(key);

  Future<void> _reveal(String? key) async {
    try {
      final data = await ref.read(engineProvider).revealImage(state.item!.image, password: key);
      state = RevealState(status: RevealStatus.ready, item: state.item, hint: data.hint, data: data);
      ref.read(vaultProvider.notifier).markOpened(itemId);
    } on EngineFailure catch (e) {
      state = e.kind == EngineFailureKind.wrongKey
          ? RevealState(status: RevealStatus.needsKey, item: state.item, hint: state.hint, error: 'Esa no es la clave.')
          : RevealState(status: RevealStatus.failed, item: state.item, error: _message(e));
    }
  }

  static String _message(EngineFailure e) => switch (e.kind) {
    EngineFailureKind.notFound => 'Este archivo no guarda ningún secreto.',
    EngineFailureKind.corrupted => 'El secreto está demasiado dañado para abrirlo.',
    EngineFailureKind.unsupported => 'Este candado todavía no está disponible.',
    _ => 'No se pudo abrir.',
  };
}

final revealControllerProvider = NotifierProvider.autoDispose.family<RevealController, RevealState, String>(RevealController.new);
