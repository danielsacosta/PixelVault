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
    expect(e.capacityImage(1, 1), 3);
  });
}
