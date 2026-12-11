import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/carriers.dart';
import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/media_port.dart';
import '../../../data/settings_repository.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';
import '../domain/hide_flow.dart';

/// Drives "Esconder": picks the photo, audio or video, validates input,
/// seals through the engine, stores the sealed file, measures what
/// survives, shares it.
class HideController extends Notifier<HideState> {
  HideController(this.format);

  final MediaFormat format;

  /// The prepared photo (image) or the picked file (audio, video).
  PvImage? _cover;
  Uint8List? _file;

  @override
  HideState build() => HideState(format: format);

  EngineGateway get _engine => ref.read(engineProvider);

  void setMessage(String v) => state = state.copyWith(message: v);
  void setPassword(String v) => state = state.copyWith(password: v);
  void setHint(String v) => state = state.copyWith(hint: v);
  void rotateLock(int delta) => state = state.rotateLock(delta);
  void chooseTime(int i) => state = state.copyWith(timeIndex: i);

  /// Moves on; opening the seal step plans the seal, so the animation can
  /// show the real bits going to their real places while you hold.
  void next() {
    final before = state.step;
    state = state.next();
    if (before != HideStep.seal && state.step == HideStep.seal) _planning = _plan()..ignore();
  }

  Future<SealPlan>? _planning;
  Future<Uint8List>? _writing;

  /// The bits, the places, and for "Tiempo" this phone's speed.
  Future<SealPlan> _plan() async {
    final (cover, file) = (_cover, _file);
    if (file == null) throw const EngineFailure(EngineFailureKind.invalidInput, 'no file');
    final engine = _engine;
    final (message, lockType, sender, time) = (state.message, state.lock.type, _sender, state.time);
    final squarings = lockType == LockType.timeLock ? await engine.timeLockSquarings(workSeconds(time)) : 0;
    final lock = state.lockChoice(squarings: squarings);
    final plan = await switch (format) {
      MediaFormat.image => engine.planImage(cover!.width, cover.height, message, lock, sender: sender),
      MediaFormat.audio => engine.planAudio(state.clip!, message, lock, sender: sender),
      MediaFormat.video => engine.planVideo(file, message, lock, sender: sender),
    };
    if (ref.mounted) state = state.copyWith(plan: plan);
    return plan;
  }

  /// The real write starts as soon as you start holding, so it runs while you
  /// watch it; it only counts once the hold reaches the end.
  void startWriting() {
    if (state.step != HideStep.seal || _file == null) return;
    final engine = _engine;
    _writing ??= (_planning ??= _plan()).then((plan) => _write(engine, plan))..ignore();
  }

  /// [engine] is read before any wait: the screen may be gone by now.
  Future<Uint8List> _write(EngineGateway engine, SealPlan plan) async {
    return switch (format) {
      MediaFormat.image => engine.encodePng(await engine.sealImageWith(_cover!, plan)),
      MediaFormat.audio => engine.sealAudioWith(_file!, plan),
      MediaFormat.video => engine.sealVideoWith(_file!, plan),
    };
  }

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

  /// Lets the user choose the file that will carry the secret.
  Future<void> pickPhoto() async {
    if (state.step != HideStep.message || state.busy) return;
    state = state.copyWith(busy: true, clearError: true);
    final file = await ref.read(mediaPortProvider).pick(format);
    if (!ref.mounted) return;
    if (file == null) {
      state = state.copyWith(busy: false);
      return;
    }
    final engine = _engine;
    final card = _sender == null ? null : utf8.encode(_sender!.name).length;
    try {
      final int Function(LockType) room;
      Uint8List? preview;
      AudioClip? clip;
      var frames = const <Uint8List>[];
      var (width, height) = (0, 0);
      switch (format) {
        case MediaFormat.image:
          final cover = await engine.prepareCover(file);
          preview = await engine.encodePng(cover);
          _cover = cover;
          (width, height) = (cover.width, cover.height);
          room = (l) => engine.messageCapacity(cover.width, cover.height, l, senderNameBytes: card);
        case MediaFormat.audio:
          final a = clip = await engine.audioInfo(file);
          room = (l) => engine.audioMessageCapacity(a, l, senderNameBytes: card);
        case MediaFormat.video:
          final v = await engine.videoInfo(file);
          preview = await engine.encodePng(v.poster);
          frames = [for (final f in v.strip) await engine.encodePng(f)];
          (width, height) = (v.width, v.height);
          room = (l) => engine.videoMessageCapacity(v, l, senderNameBytes: card);
      }
      if (!ref.mounted) return;
      _file = file;
      final capacities = {
        for (final o in lockOptions)
          if (o.available) o.type: room(o.type),
      };
      state = state.copyWith(busy: false, capacities: capacities, preview: preview, clip: clip, frames: frames, mediaWidth: width, mediaHeight: height);
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(busy: false, error: e.kind == EngineFailureKind.tooLong ? format.tooLong(e.detail) : format.unreadable());
    }
  }

  /// Called when the hold gesture reaches 100 %.
  Future<void> seal() async {
    if (state.step != HideStep.seal || state.busy || _file == null) return;
    state = state.copyWith(busy: true, clearError: true);
    // Read everything the async steps need now: the user may leave mid-way.
    final engine = _engine;
    final vault = ref.read(vaultProvider.notifier);
    final lockType = state.lock.type;
    final toName = lockType == LockType.recipient ? state.recipient?.name : null;
    try {
      // The same bits the animation showed: planned when the step opened,
      // written since the hold began.
      final sealed = await (_writing ??= (_planning ??= _plan()).then((plan) => _write(engine, plan)));
      // Once sealed, the secret goes to the vault even if the screen is gone.
      final item = await vault.add(format: format, lock: lockType, mine: true, file: sealed, toName: toName);
      if (!ref.mounted) return;
      state = state.copyWith(busy: false, step: HideStep.done, resultId: item.id, result: sealed);
      final report = await engine.survivalOfFile(format, sealed);
      if (!ref.mounted) return;
      state = state.copyWith(survival: report);
    } on EngineFailure catch (e) {
      // A failed plan or write can be tried again.
      _planning = null;
      _writing = null;
      if (!ref.mounted) return;
      state = state.copyWith(
        busy: false,
        error: switch (e.kind) {
          EngineFailureKind.capacityExceeded => 'El mensaje no cabe en este archivo.',
          EngineFailureKind.unsupported => 'Este ${format.noun} no puede llevar este mensaje. Prueba con uno más corto o con otro ${format.noun}.',
          _ => 'No se pudo sellar. Intenta de nuevo.',
        },
      );
    }
  }

  String get _fileName => 'pixelvault-${state.resultId}.${extensionOf(format)}';

  Future<void> share() async {
    final file = state.result;
    if (file != null) await ref.read(mediaPortProvider).share(file, name: _fileName);
  }

  Future<void> save() async {
    final file = state.result;
    if (file == null) return;
    final ok = await ref.read(mediaPortProvider).save(file, name: _fileName);
    if (ok) {
      state = state.copyWith(
        notice: format == MediaFormat.image
            ? 'Guardada. Compártela como archivo para que llegue intacta.'
            : 'Guardado. Compártelo como archivo para que llegue intacto.',
      );
    }
  }
}

final hideControllerProvider = NotifierProvider.autoDispose.family<HideController, HideState, MediaFormat>(HideController.new);
