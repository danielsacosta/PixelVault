import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

Future<RevealState> _open(EngineGateway engine, {PvImage? image, bool addItem = true}) async {
  final c = ProviderContainer(overrides: [engineProvider.overrideWithValue(engine)]);
  addTearDown(c.dispose);
  var id = 'missing';
  if (addItem) {
    id = c.read(vaultProvider.notifier).add(format: MediaFormat.image, lock: LockType.open, from: 'Ana', image: image ?? tinyImage()).id;
  }
  final sub = c.listen(revealControllerProvider(id), (_, _) {});
  addTearDown(sub.close);
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return c.read(revealControllerProvider(id));
}

void main() {
  test('unknown item fails', () async {
    expect((await _open(FakeEngine(), addItem: false)).status, RevealStatus.failed);
  });

  test('open lock reveals immediately', () async {
    final e = FakeEngine();
    final sealed = await e.sealImage(tinyImage(), 'hola', const OpenLock());
    final s = await _open(e, image: sealed);
    expect(s.status, RevealStatus.ready);
    expect(s.data!.message, 'hola');
  });

  test('file without secret explains it', () async {
    final s = await _open(FakeEngine());
    expect((s.status, s.error), (RevealStatus.failed, 'Este archivo no guarda ningún secreto.'));
  });

  test('each failure kind has a human message', () async {
    for (final k in [EngineFailureKind.corrupted, EngineFailureKind.unsupported, EngineFailureKind.invalidInput]) {
      final s = await _open(_BrokenEngine(k));
      expect(s.status, RevealStatus.failed);
      expect(s.error, isNotEmpty);
    }
  });
}
