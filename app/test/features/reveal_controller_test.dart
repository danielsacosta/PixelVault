import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/identity.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/engine_provider.dart';
import 'package:pixelvault/engine/fake_engine.dart';
import 'package:pixelvault/features/reveal/application/reveal_controller.dart';

import '../helpers/harness.dart';

class _BrokenEngine extends FakeEngine {
  _BrokenEngine(this.kind);
  final EngineFailureKind kind;

  @override
  Future<Inspection> inspectImage(PvImage image) => throw EngineFailure(kind);
}

class _Ctx {
  _Ctx(this.c, this.id, this.media, this.screen);
  final ProviderContainer c;

  /// The reveal screen listening; closing it is leaving the screen.
  final ProviderSubscription<RevealState> screen;
  final String id;
  final MemoryMediaPort media;

  RevealState get state => c.read(revealControllerProvider(id));
  RevealController get controller => c.read(revealControllerProvider(id).notifier);
}

Future<_Ctx> _open(
  EngineGateway engine, {
  Uint8List? file,
  bool addItem = true,
  VaultStorage? storage,
  MediaFormat format = MediaFormat.image,
  void Function(VaultNotifier, String)? before,
}) async {
  final media = MemoryMediaPort();
  final c = ProviderContainer(
    overrides: [
      engineProvider.overrideWithValue(engine),
      identityProvider.overrideWithValue(identityOf(engine)),
      mediaPortProvider.overrideWithValue(media),
      if (storage != null) storageProvider.overrideWithValue(storage),
    ],
  );
  addTearDown(c.dispose);
  var id = 'missing';
  if (addItem) {
    final item = await c.read(vaultProvider.notifier).add(format: format, lock: LockType.open, mine: false, file: file ?? FakeEngine.file(tinyImage()));
    id = item.id;
    before?.call(c.read(vaultProvider.notifier), id);
  }
  final sub = c.listen(revealControllerProvider(id), (_, _) {});
  addTearDown(sub.close);
  await pumpEventQueue();
  return _Ctx(c, id, media, sub);
}

/// Storage that lost an item's file.
class _LostFiles extends MemoryStorage {
  @override
  Future<Uint8List?> readFile(String id) async => null;
}

void main() {
  test('unknown item fails', () async {
    expect((await _open(FakeEngine(), addItem: false)).state.status, RevealStatus.failed);
  });

  test('open lock reveals immediately and marks the item opened', () async {
    final e = FakeEngine();
    final ctx = await _open(e, file: await sealedFile(e, 'hola'));
    expect(ctx.state.status, RevealStatus.ready);
    expect(ctx.state.data!.message, 'hola');
    expect(ctx.c.read(vaultProvider.notifier).byId(ctx.id)!.opened, isTrue);
  });

  test('password lock asks for the key, then opens', () async {
    final e = FakeEngine();
    final ctx = await _open(
      e,
      file: await sealedFile(
        e,
        'x',
        lock: const PasswordLock(password: 'k', hint: 'h'),
      ),
    );
    expect((ctx.state.status, ctx.state.hint), (RevealStatus.needsKey, 'h'));
    await ctx.controller.submitKey('no');
    expect(ctx.state.error, 'Esa no es la clave.');
    await ctx.controller.submitKey('k');
    expect(ctx.state.data!.message, 'x');
  });

  test('file without secret explains it', () async {
    final s = (await _open(FakeEngine())).state;
    expect((s.status, s.error), (RevealStatus.failed, 'Este archivo no guarda ningún secreto.'));
  });

  test('a lost or unreadable file fails gently', () async {
    expect((await _open(FakeEngine(), storage: _LostFiles())).state.error, 'No encontramos ese secreto.');
    expect((await _open(FakeEngine(), file: Uint8List.fromList([1]))).state.error, 'No podemos abrir ese archivo.');
  });

  test('each failure kind has a human message', () async {
    for (final k in [EngineFailureKind.corrupted, EngineFailureKind.unsupported, EngineFailureKind.invalidInput]) {
      final s = (await _open(_BrokenEngine(k))).state;
      expect(s.status, RevealStatus.failed);
      expect(s.error, isNotEmpty);
    }
  });

  test('leaving before the engine answers does not crash and leaves it unopened', () async {
    final e = FakeEngine(delay: const Duration(milliseconds: 20));
    final media = MemoryMediaPort();
    final c = ProviderContainer(overrides: [engineProvider.overrideWithValue(e), mediaPortProvider.overrideWithValue(media)]);
    addTearDown(c.dispose);
    final item = await c.read(vaultProvider.notifier).add(format: MediaFormat.image, lock: LockType.open, mine: false, file: await sealedFile(e, 'x'));
    final sub = c.listen(revealControllerProvider(item.id), (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    c.invalidate(revealControllerProvider(item.id));
    sub.close();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(c.read(vaultProvider.notifier).byId(item.id)!.opened, isFalse);
  });

  test('share sends the stored file; delete removes it', () async {
    final e = FakeEngine();
    final file = await sealedFile(e, 'hola');
    final ctx = await _open(e, file: file);
    await ctx.controller.share();
    expect(ctx.media.shared.single.$2, file);
    expect(ctx.media.shared.single.$1, endsWith('.png'));
    await ctx.controller.delete();
    expect(ctx.state.status, RevealStatus.deleted);
    expect(ctx.c.read(vaultProvider), isEmpty);
    await ctx.controller.share();
    expect(ctx.media.shared, hasLength(1));
  });

  test('audio reveals with its spectrogram; video with its first frame', () async {
    final e = FakeEngine();
    final audio = await _open(e, format: MediaFormat.audio, file: await e.sealAudio(FakeEngine.audio(), 'suena', const OpenLock()));
    expect((audio.state.status, audio.state.data?.message), (RevealStatus.ready, 'suena'));
    expect((audio.state.picture?.photo, audio.state.picture?.clip?.columns), (null, 8));
    final video = await _open(e, format: MediaFormat.video, file: await e.sealVideo(FakeEngine.video(), 'se ve', const OpenLock()));
    expect(video.state.data?.message, 'se ve');
    expect(video.state.picture?.photo, isNotNull);
    await video.controller.share();
    expect(video.media.shared.single.$1, endsWith('.mp4'));
  });

  test('Tiempo: works in quarter-second steps, saves progress, then opens', () async {
    final e = FakeEngine(squaringsPerSecond: 8);
    final file = await e.sealAudio(FakeEngine.audio(seconds: 120), 'ya', const TimeLock(squarings: 40));
    final ctx = await _open(e, format: MediaFormat.audio, file: file);
    for (var i = 0; i < 40 && ctx.state.status != RevealStatus.ready; i++) {
      await pumpEventQueue();
    }
    expect((ctx.state.status, ctx.state.data?.message), (RevealStatus.ready, 'ya'));
    expect(e.timeSteps, List.filled(20, 2));
    expect(ctx.state.time?.percent, 100);
    expect(ctx.c.read(vaultProvider.notifier).byId(ctx.id)!.timeDone, 40);
  });

  test('Tiempo resumes from the saved progress', () async {
    final e = FakeEngine(squaringsPerSecond: 40);
    final file = await e.sealImage(tinyImage(), 'sigue', const TimeLock(squarings: 35));
    final ctx = await _open(e, file: FakeEngine.file(file), before: (vault, id) => vault.setTimeProgress(id, 30, Uint8List.fromList([0, 0, 0, 30])));
    for (var i = 0; i < 10 && ctx.state.status != RevealStatus.ready; i++) {
      await pumpEventQueue();
    }
    expect(ctx.state.data?.message, 'sigue');
    expect(e.timeSteps, [5]);
  });

  test('Tiempo: leaving keeps the work done so far', () async {
    final e = _Paused(pauseAfter: 3);
    final file = await e.sealImage(tinyImage(), 'luego', const TimeLock(squarings: 100));
    final ctx = await _open(e, file: FakeEngine.file(file));
    expect(ctx.state.status, RevealStatus.solving);
    ctx.screen.close();
    await pumpEventQueue(); // autoDispose drops the controller
    e.gate.complete();
    await pumpEventQueue();
    final item = ctx.c.read(vaultProvider.notifier).byId(ctx.id)!;
    expect((item.timeDone, item.opened), (15, false));
    expect(item.timeX, [0, 0, 0, 15]);
  });

  test('Tiempo: a wrong result fails instead of asking for a key', () async {
    final e = _WrongSteps();
    final file = await e.sealImage(tinyImage(), 'x', const TimeLock(squarings: 4));
    final ctx = await _open(e, file: FakeEngine.file(file));
    for (var i = 0; i < 10 && ctx.state.status == RevealStatus.solving; i++) {
      await pumpEventQueue();
    }
    expect((ctx.state.status, ctx.state.error), (RevealStatus.failed, 'No se pudo abrir.'));
  });
}

/// Holds the [pauseAfter]th step of work until [gate] opens.
class _Paused extends FakeEngine {
  _Paused({required this.pauseAfter}) : super(squaringsPerSecond: 20);
  final int pauseAfter;
  final gate = Completer<void>();

  @override
  Future<Uint8List> timeLockStep(Uint8List modulus, Uint8List? x, int steps) async {
    final next = await super.timeLockStep(modulus, x, steps);
    if (timeSteps.length == pauseAfter) await gate.future;
    return next;
  }
}

class _WrongSteps extends FakeEngine {
  @override
  Future<Uint8List> timeLockStep(Uint8List modulus, Uint8List? x, int steps) async => Uint8List.fromList([9]);
}
