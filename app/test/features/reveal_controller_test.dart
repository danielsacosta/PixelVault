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
  _Ctx(this.c, this.id, this.media);
  final ProviderContainer c;
  final String id;
  final MemoryMediaPort media;

  RevealState get state => c.read(revealControllerProvider(id));
  RevealController get controller => c.read(revealControllerProvider(id).notifier);
}

Future<_Ctx> _open(EngineGateway engine, {Uint8List? file, bool addItem = true, VaultStorage? storage}) async {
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
    final item = await c
        .read(vaultProvider.notifier)
        .add(format: MediaFormat.image, lock: LockType.open, mine: false, file: file ?? FakeEngine.file(tinyImage()));
    id = item.id;
  }
  final sub = c.listen(revealControllerProvider(id), (_, _) {});
  addTearDown(sub.close);
  await pumpEventQueue();
  return _Ctx(c, id, media);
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
}
