import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/media_port.dart';
import '../../../data/settings_repository.dart';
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

  /// Picks the connection a "Solo para" secret is for.
  void chooseRecipient(Connection c) => state = state.copyWith(
    recipient: Recipient(id: c.id, name: c.name, public: c.public),
  );

  /// Opens the flow already pointed at [c] (from Conectar): "Solo para" chosen.
  void startFor(Connection c) {
    final i = lockOptions.indexWhere((o) => o.type == LockType.recipient);
    state = state.copyWith(
      lockIndex: i,
      recipient: Recipient(id: c.id, name: c.name, public: c.public),
    );
  }

  /// Your card goes in every secret once you have a name, so whoever opens
  /// it can connect with you.
  SealSender? get _sender {
    final name = ref.read(settingsProvider).name;
    return name.isEmpty ? null : SealSender(secret: ref.read(identityProvider).secret, name: name);
  }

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
      final card = _sender == null ? null : utf8.encode(_sender!.name).length;
      final capacities = {
        for (final o in lockOptions)
          if (o.available) o.type: _engine.messageCapacity(cover.width, cover.height, o.type, senderNameBytes: card),
      };
      state = state.copyWith(busy: false, capacities: capacities, preview: preview);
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
    final (message, lockChoice, lockType, sender) = (state.message, state.lockChoice, state.lock.type, _sender);
    final toName = lockType == LockType.recipient ? state.recipient?.name : null;
    try {
      final sealed = await engine.sealImage(cover, message, lockChoice, sender: sender);
      final file = await engine.encodePng(sealed);
      // Once sealed, the secret goes to the vault even if the screen is gone.
      final item = await vault.add(format: format, lock: lockType, mine: true, file: file, toName: toName);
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
