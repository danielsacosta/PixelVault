import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/engine_provider.dart';
import 'package:pixelvault/engine/fake_engine.dart';
import 'package:pixelvault/features/hide/application/hide_controller.dart';
import 'package:pixelvault/features/hide/domain/hide_flow.dart';

class _Ctx {
  _Ctx(this.c, this.media, this.engine);
  final ProviderContainer c;
  final MemoryMediaPort media;
  final FakeEngine engine;

  final provider = hideControllerProvider(MediaFormat.image);
  HideState get state => c.read(provider);
  HideController get controller => c.read(provider.notifier);
}

_Ctx _ctx({FakeEngine? engine}) {
  final media = MemoryMediaPort();
  final e = engine ?? FakeEngine();
  final c = ProviderContainer(overrides: [engineProvider.overrideWithValue(e), mediaPortProvider.overrideWithValue(media)]);
  addTearDown(c.dispose);
  final ctx = _Ctx(c, media, e);
  final sub = c.listen(ctx.provider, (_, _) {});
  addTearDown(sub.close);
  return ctx;
}

Future<void> _toSeal(_Ctx x, {String message = 'hola'}) async {
  x.media.willPick(FakeEngine.photo());
  await x.controller.pickPhoto();
  x.controller
    ..setMessage(message)
    ..next()
    ..next();
}

void main() {
  test('cancelling the picker changes nothing', () async {
    final x = _ctx();
    await x.controller.pickPhoto();
    expect((x.state.hasPhoto, x.state.busy, x.state.error), (false, false, null));
  });

  test('a picked photo sets capacity and preview', () async {
    final x = _ctx(engine: FakeEngine(capacity: 50));
    x.media.willPick(FakeEngine.photo());
    await x.controller.pickPhoto();
    expect(x.state.capacity, 50);
    expect(x.state.preview, isNotNull);
  });

  test('an unreadable file explains itself', () async {
    final x = _ctx();
    x.media.willPick(Uint8List.fromList([1, 2]));
    await x.controller.pickPhoto();
    expect(x.state.error, 'No podemos abrir esa foto. Prueba con otra.');
    expect(x.state.hasPhoto, isFalse);
  });

  test('sealing stores the PNG, measures survival, then shares and saves it', () async {
    final x = _ctx();
    await _toSeal(x);
    expect(x.state.step, HideStep.seal);
    await x.controller.seal();
    expect(x.state.step, HideStep.done);
    expect(x.state.survival, hasLength(4));
    final item = x.c.read(vaultProvider).single;
    expect((item.id, item.mine), (x.state.resultId, true));
    expect(await x.c.read(vaultProvider.notifier).fileOf(item.id), x.state.result);

    await x.controller.share();
    expect(x.media.shared.single.$1, 'pixelvault-${item.id}.png');
    x.media.saveAccepted = false;
    await x.controller.save();
    expect(x.state.notice, isNull);
    x.media.saveAccepted = true;
    await x.controller.save();
    expect(x.state.notice, startsWith('Guardada.'));
  });

  test('seal is ignored before the seal step; share and save before sealing do nothing', () async {
    final x = _ctx();
    await x.controller.seal();
    await x.controller.share();
    await x.controller.save();
    expect(x.engine.sealCalls, 0);
    expect(x.media.shared, isEmpty);
    expect(x.media.saved, isEmpty);
  });

  test('capacity failure has its own sentence', () async {
    final x = _ctx(engine: FakeEngine(capacity: 3));
    x.media.willPick(FakeEngine.photo(width: 2, height: 2));
    await x.controller.pickPhoto();
    x.controller.setMessage('abc');
    x.controller
      ..next()
      ..next();
    await x.controller.seal();
    expect(x.state.error, 'El mensaje no cabe en este archivo.');
  });

  test('leaving while survival is measured keeps the secret and does not crash', () async {
    final slow = _SlowSurvival();
    final x = _ctx(engine: slow);
    await _toSeal(x);
    final sealing = x.controller.seal();
    await pumpEventQueue();
    x.c.invalidate(x.provider); // the screen went away
    slow.gate.complete();
    await sealing;
    expect(x.c.read(vaultProvider), hasLength(1));
  });

  test('leaving while a photo is being picked does not crash', () async {
    final x = _ctx();
    final picked = Completer<Uint8List?>();
    final c2 = ProviderContainer(overrides: [engineProvider.overrideWithValue(x.engine), mediaPortProvider.overrideWithValue(_SlowPick(picked))]);
    addTearDown(c2.dispose);
    final sub = c2.listen(x.provider, (_, _) {});
    final picking = c2.read(x.provider.notifier).pickPhoto();
    c2.invalidate(x.provider);
    picked.complete(FakeEngine.photo());
    await picking;
    sub.close();
  });

  test('other seal failures ask to try again', () async {
    final x = _ctx(engine: _FailingSeal());
    await _toSeal(x);
    await x.controller.seal();
    expect(x.state.error, 'No se pudo sellar. Intenta de nuevo.');
  });
}

class _SlowSurvival extends FakeEngine {
  final gate = Completer<void>();

  @override
  Future<List<ChannelSurvival>> survival(PvImage sealed) async {
    await gate.future;
    return super.survival(sealed);
  }
}

class _FailingSeal extends FakeEngine {
  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock, {SealSender? sender}) => throw const EngineFailure(EngineFailureKind.corrupted);
}

class _SlowPick extends MemoryMediaPort {
  _SlowPick(this.answer);
  final Completer<Uint8List?> answer;

  @override
  Future<Uint8List?> pickImage() => answer.future;
}
