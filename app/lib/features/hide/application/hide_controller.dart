import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/demo_cover.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';
import '../domain/hide_flow.dart';

/// Drives "Esconder": validates input, seals through the engine, stores the result.
class HideController extends Notifier<HideState> {
  HideController(this.format);

  final MediaFormat format;
  late final PvImage _cover = demoCover(seed: format.index + 1);

  @override
  HideState build() {
    final engine = ref.watch(engineProvider);
    return HideState(format: format, capacity: engine.capacityImage(_cover.width, _cover.height));
  }

  void setMessage(String v) => state = state.copyWith(message: v);
  void setPassword(String v) => state = state.copyWith(password: v);
  void setHint(String v) => state = state.copyWith(hint: v);
  void rotateLock(int delta) => state = state.rotateLock(delta);
  void next() => state = state.next();

  /// Called when the hold gesture reaches 100 %.
  Future<void> seal() async {
    if (state.step != HideStep.seal || state.busy) return;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final sealed = await ref.read(engineProvider).sealImage(_cover, state.message, state.lockChoice);
      final item = ref.read(vaultProvider.notifier).add(format: format, lock: state.lock.type, from: 'Tú', image: sealed);
      state = state.copyWith(busy: false, step: HideStep.done, resultId: item.id);
    } on EngineFailure catch (e) {
      state = state.copyWith(
        busy: false,
        error: switch (e.kind) {
          EngineFailureKind.capacityExceeded => 'El mensaje no cabe en este archivo.',
          _ => 'No se pudo sellar. Intenta de nuevo.',
        },
      );
    }
  }
}

final hideControllerProvider = NotifierProvider.autoDispose.family<HideController, HideState, MediaFormat>(HideController.new);
