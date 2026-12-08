import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/carriers.dart';
import '../../../data/connections_repository.dart';
import '../../../data/identity.dart';
import '../../../data/media_port.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../../../engine/engine_provider.dart';
import '../domain/time_progress.dart';

/// [solving]: a "Tiempo" lock is being computed on this phone.
enum RevealStatus { loading, needsKey, solving, ready, failed, deleted }

class RevealState {
  const RevealState({this.status = RevealStatus.loading, this.item, this.hint = '', this.data, this.error, this.picture, this.time});

  final RevealStatus status;
  final VaultItem? item;
  final String hint;
  final RevealData? data;
  final String? error;

  /// What the secret travels in: the photo, the video's first frame or the audio's spectrogram.
  final Picture? picture;

  /// How far opening a "Tiempo" secret got.
  final TimeProgress? time;

  RevealState copyWith({RevealStatus? status, VaultItem? item, String? hint, RevealData? data, String? error, bool clearError = false, TimeProgress? time}) =>
      RevealState(
        status: status ?? this.status,
        item: item ?? this.item,
        hint: hint ?? this.hint,
        data: data ?? this.data,
        error: clearError ? null : (error ?? this.error),
        picture: picture,
        time: time ?? this.time,
      );
}

/// Opens a vault item: reads its file, inspects the lock, asks for a key or
/// does the "Tiempo" work if needed, reveals. Also shares or deletes the item.
class RevealController extends Notifier<RevealState> {
  RevealController(this.itemId);

  final String itemId;
  Uint8List? _file;

  /// How often "Tiempo" progress is written to the vault, in steps of work.
  static const saveEvery = 8;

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
    final item = state.item!;
    final file = await ref.read(vaultProvider.notifier).fileOf(itemId);
    if (!ref.mounted) return;
    if (file == null) {
      state = state.copyWith(status: RevealStatus.failed, error: 'No encontramos ese secreto.');
      return;
    }
    _file = file;
    try {
      final picture = await engine.pictureOf(item.format, file);
      if (!ref.mounted) return;
      state = RevealState(item: state.item, picture: picture);
      final info = await engine.inspectFile(item.format, file);
      if (!ref.mounted) return;
      final puzzle = info.time;
      if (info.lock == LockType.password) {
        state = state.copyWith(status: RevealStatus.needsKey, hint: info.hint);
      } else if (puzzle != null) {
        await _solve(puzzle);
      } else {
        await _reveal(const Unlock());
      }
    } on EngineFailure catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(status: RevealStatus.failed, error: _message(e));
    }
  }

  Future<void> submitKey(String key) => _reveal(Unlock(password: key));

  /// "Tiempo": squares step by step from where it was left, saving progress
  /// as it goes, then opens with the result. Leaving the screen stops it.
  Future<void> _solve(TimePuzzle puzzle) async {
    final engine = _engine;
    final vault = ref.read(vaultProvider.notifier);
    final item = vault.byId(itemId)!;
    // Saved progress is only good with the result it got to.
    var (done, x) = item.timeX == null ? (0, null) : (item.timeDone, item.timeX);
    // About a quarter second of work per step keeps the screen lively.
    final perSecond = await engine.timeLockSquarings(1);
    final chunk = math.max(1, perSecond ~/ 4);
    var progress = TimeProgress(done: done, total: puzzle.squarings, perSecond: perSecond);
    if (!ref.mounted) return;
    state = state.copyWith(status: RevealStatus.solving, time: progress);
    var unsaved = 0;
    while (done < puzzle.squarings) {
      final n = math.min(chunk, puzzle.squarings - done);
      final next = await engine.timeLockStep(puzzle.modulus, x, n);
      (done, x) = (done + n, next);
      if (++unsaved >= saveEvery || done == puzzle.squarings) {
        unsaved = 0;
        await vault.setTimeProgress(itemId, done, next);
      }
      if (!ref.mounted) {
        if (unsaved > 0) await vault.setTimeProgress(itemId, done, next);
        return;
      }
      progress = progress.copyWith(done: done);
      state = state.copyWith(time: progress);
    }
    await _reveal(Unlock(time: x));
  }

  Future<void> _reveal(Unlock unlock) async {
    final file = _file;
    final item = state.item;
    if (file == null || item == null) return;
    final vault = ref.read(vaultProvider.notifier);
    final connections = ref.read(connectionsProvider.notifier);
    final identity = ref.read(identityProvider);
    try {
      final data = await _engine.revealFile(item.format, file, Unlock(password: unlock.password, identity: identity.secret, time: unlock.time));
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
      state = e.kind == EngineFailureKind.wrongKey && unlock.time == null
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

  /// Shares the item's file again (the sealed file, or what you received).
  Future<void> share() async {
    final media = ref.read(mediaPortProvider);
    final item = state.item;
    final file = await ref.read(vaultProvider.notifier).fileOf(itemId);
    if (file != null && item != null) await media.share(file, name: item.fileName);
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
