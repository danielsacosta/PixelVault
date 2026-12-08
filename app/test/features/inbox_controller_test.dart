import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/engine_provider.dart';
import 'package:pixelvault/engine/fake_engine.dart';
import 'package:pixelvault/features/inbox/application/inbox_controller.dart';

import '../helpers/harness.dart';

class _Broken extends FakeEngine {
  _Broken(this.kind);
  final EngineFailureKind kind;

  @override
  Future<Inspection> inspectImage(PvImage image) => throw EngineFailure(kind);
}

(ProviderContainer, MemoryMediaPort) _ctx([FakeEngine? engine]) {
  final media = MemoryMediaPort();
  final c = ProviderContainer(overrides: [engineProvider.overrideWithValue(engine ?? FakeEngine()), mediaPortProvider.overrideWithValue(media)]);
  addTearDown(c.dispose);
  return (c, media);
}

void main() {
  test('a file with a secret enters the vault as received, once', () async {
    final e = FakeEngine();
    final (c, _) = _ctx(e);
    final file = await sealedFile(e, 'hola', lock: const PasswordLock(password: 'k'));
    await c.read(inboxProvider.notifier).receive(file);
    final s = c.read(inboxProvider);
    expect(s.status, InboxStatus.received);
    final item = c.read(vaultProvider).single;
    expect((item.id, item.mine, item.lock), (s.itemId, false, LockType.password));

    await c.read(inboxProvider.notifier).receive(file);
    expect(c.read(inboxProvider).itemId, item.id);
    expect(c.read(vaultProvider), hasLength(1));
    c.read(inboxProvider.notifier).reset();
    expect(c.read(inboxProvider).status, InboxStatus.idle);
  });

  test('picking: cancel, or receive what was picked', () async {
    final e = FakeEngine();
    final (c, media) = _ctx(e);
    await c.read(inboxProvider.notifier).pick();
    expect(c.read(inboxProvider).status, InboxStatus.cancelled);
    media.willPick(await sealedFile(e, 'hola'));
    await c.read(inboxProvider.notifier).pick();
    expect(c.read(inboxProvider).status, InboxStatus.received);
  });

  test('files that cannot be opened say why and stay out of the vault', () async {
    final cases = <(FakeEngine, Uint8List, String)>[
      (FakeEngine(), FakeEngine.photo(), 'Este archivo no guarda ningún secreto.'),
      (FakeEngine(), Uint8List.fromList([1, 2, 3]), 'No podemos abrir ese archivo. Prueba con una foto, un audio o un video.'),
      (_Broken(EngineFailureKind.corrupted), FakeEngine.photo(), 'El secreto está demasiado dañado para abrirlo.'),
      (_Broken(EngineFailureKind.unsupported), FakeEngine.photo(), 'Este secreto es de una versión más nueva. Actualiza la app.'),
      (_LongAudio(), FakeEngine.audio(), 'Ese archivo es demasiado largo para guardar un secreto.'),
    ];
    for (final (engine, file, message) in cases) {
      final (c, _) = _ctx(engine);
      await c.read(inboxProvider.notifier).receive(file);
      expect((c.read(inboxProvider).status, c.read(inboxProvider).error), (InboxStatus.failed, message));
      expect(c.read(vaultProvider), isEmpty);
    }
  });

  test('audios and videos with a secret enter the vault with their format', () async {
    final e = FakeEngine();
    final (c, _) = _ctx(e);
    await c.read(inboxProvider.notifier).receive(await e.sealAudio(FakeEngine.audio(), 'a', const OpenLock()));
    await c.read(inboxProvider.notifier).receive(await e.sealVideo(FakeEngine.video(), 'v', const PasswordLock(password: 'k')));
    expect(c.read(vaultProvider).map((i) => (i.format, i.lock)), {(MediaFormat.video, LockType.password), (MediaFormat.audio, LockType.open)});
  });
}

class _LongAudio extends FakeEngine {
  @override
  Future<Inspection> inspectAudio(Uint8List file) => throw const EngineFailure(EngineFailureKind.tooLong, '180');
}
