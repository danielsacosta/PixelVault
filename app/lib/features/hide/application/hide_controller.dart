import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/media_port.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';
import '../domain/hide_flow.dart';

/// Drives "Esconder": picks the photo, validates input, seals through the
/// engine, stores the sealed file, measures what survives, shares it.
class HideController extends Notifier<HideState> {
  HideController(this.format);

  final MediaFormat format;
  PvImage? _cover;

  @override
  HideState build() => HideState(format: format);

  EngineGateway get _engine => ref.read(engineProvider);

  void setMessage(String v) => state = state.copyWith(message: v);
  void setPassword(String v) => state = state.copyWith(password: v);
  void setHint(String v) => state = state.copyWith(hint: v);
  void rotateLock(int delta) => state = state.rotateLock(delta);
  void next() => state = state.next();

  /// Lets the user choose the photo that will carry the secret.
  Future<void> pickPhoto() async {
    if (state.step != HideStep.message || state.busy) return;
    state = state.copyWith(busy: true, clearError: true);
    final file = await ref.read(mediaPortProvider).pickImage();
    if (!ref.mounted) return;
    if (file == null) {
      state = state.copyWith(busy: false);
      return;
    }
    try {
      final cover = await _engine.prepareCover(file);
      final preview = await _engine.encodePng(cover);
      if (!ref.mounted) return;
      _cover = cover;
      state = state.copyWith(busy: false, capacity: _engine.capacityImage(cover.width, cover.height), preview: preview);
    } on EngineFailure {
      if (!ref.mounted) return;
      state = state.copyWith(busy: false, error: 'No podemos abrir esa foto. Prueba con otra.');
    }
  }

  /// Called when the hold gesture reaches 100 %.
  Future<void> seal() async {
    final cover = _cover;
    if (state.step != HideStep.seal || state.busy || cover == null) return;
    state = state.copyWith(busy: true, clearError: true);
    // Read everything the async steps need now: the user may leave mid-way.
    final engine = _engine;
    final vault = ref.read(vaultProvider.notifier);
    final (message, lockChoice, lockType) = (state.message, state.lockChoice, state.lock.type);
    try {
      final sealed = await engine.sealImage(cover, message, lockChoice);
      final file = await engine.encodePng(sealed);
      // Once sealed, the secret goes to the vault even if the screen is gone.
      final item = await vault.add(format: format, lock: lockType, mine: true, file: file);
      if (!ref.mounted) return;
      state = state.copyWith(busy: false, step: HideStep.done, resultId: item.id, result: file);
      final report = await engine.survival(sealed);
      if (!ref.mounted) return;
      state = state.copyWith(survival: report);
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        busy: false,
        error: switch (e.kind) {
          EngineFailureKind.capacityExceeded => 'El mensaje no cabe en este archivo.',
          _ => 'No se pudo sellar. Intenta de nuevo.',
        },
      );
    }
  }

  String get _fileName => 'pixelvault-${state.resultId}.png';

  Future<void> share() async {
    final file = state.result;
    if (file != null) await ref.read(mediaPortProvider).share(file, name: _fileName);
  }

  Future<void> save() async {
    final file = state.result;
    if (file == null) return;
    final ok = await ref.read(mediaPortProvider).save(file, name: _fileName);
    if (ok) state = state.copyWith(notice: 'Guardada. Compártela como archivo para que llegue intacta.');
  }
}

final hideControllerProvider = NotifierProvider.autoDispose.family<HideController, HideState, MediaFormat>(HideController.new);
