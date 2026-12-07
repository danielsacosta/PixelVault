import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

import '../helpers/harness.dart';

void main() {
  final cover = tinyImage();

  test('round trip with open lock', () async {
    final e = FakeEngine();
    final sealed = await e.sealImage(cover, 'hola', const OpenLock());
    expect((await e.inspectImage(sealed)).lock, LockType.open);
    expect((await e.revealImage(sealed)).message, 'hola');
    expect(e.sealCalls, 1);
  });

  test('password lock checks the key and exposes the hint', () async {
    final e = FakeEngine();
    final sealed = await e.sealImage(cover, 'x', const PasswordLock(password: 'k', hint: 'h'));
    final info = await e.inspectImage(sealed);
    expect((info.lock, info.hint), (LockType.password, 'h'));
    await expectLater(e.revealImage(sealed, password: 'no'), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.wrongKey)));
    expect((await e.revealImage(sealed, password: 'k')).lock, LockType.password);
  });

  test('errors: empty, too long, not found', () async {
    final e = FakeEngine(capacity: 3);
    await expectLater(e.sealImage(cover, '', const OpenLock()), throwsA(isA<EngineFailure>()));
    await expectLater(
      e.sealImage(cover, 'long', const OpenLock()),
      throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.capacityExceeded)),
    );
    await expectLater(e.revealImage(cover), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.notFound)));
    expect(e.messageCapacity(1, 1, LockType.open), 3);
  });

  test('files: a sealed image survives encode and decode', () async {
    final e = FakeEngine();
    final cover = await e.prepareCover(FakeEngine.photo(width: 32, height: 16));
    expect((cover.width, cover.height), (32, 16));
    final sealed = await e.sealImage(cover, 'viaja', const OpenLock());
    final file = await e.encodePng(sealed);
    expect((await e.revealImage(await e.decodeImage(file))).message, 'viaja');
    await expectLater(e.decodeImage(Uint8List.fromList([1, 2, 3])), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.unreadable)));
    final truncated = Uint8List.fromList(file.sublist(0, 20));
    await expectLater(e.decodeImage(truncated), throwsA(isA<EngineFailure>()));
  });

  test('survival needs a secret and returns the configured report', () async {
    final e = FakeEngine();
    await expectLater(e.survival(cover), throwsA(isA<EngineFailure>()));
    final sealed = await e.sealImage(cover, 'x', const OpenLock());
    expect((await e.survival(sealed)).map((s) => s.channel), ShareChannel.values);
  });

  test('vault: right key opens, other key and garbage fail', () async {
    final e = FakeEngine();
    final k1 = e.vaultNewKey(), k2 = e.vaultNewKey();
    expect(k1, isNot(k2));
    final blob = await e.vaultSeal(k1, Uint8List.fromList([7, 8]));
    expect(await e.vaultOpen(k1, blob), [7, 8]);
    await expectLater(e.vaultOpen(k2, blob), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.wrongKey)));
    await expectLater(e.vaultOpen(k1, Uint8List(3)), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.corrupted)));
  });

  test('a secret too big for the pixels does not fit', () async {
    final e = FakeEngine();
    await expectLater(
      e.sealImage(tinyImage(2, 2), 'no cabe aquí', const OpenLock()),
      throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.capacityExceeded)),
    );
  });
}
