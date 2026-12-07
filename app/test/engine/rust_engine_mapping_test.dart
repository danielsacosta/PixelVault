import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/rust_engine.dart';
import 'package:pixelvault/src/rust/api/engine.dart' as rust;

/// Pure mapping only: the real bridge calls run in E2E (integration_test/).
void main() {
  test('every Rust lock maps to a Dart lock', () {
    expect(rust.FoundLock.values.map(RustEngine.mapLock).toSet(), LockType.values.toSet());
  });

  test('every Rust error maps to a typed failure', () {
    final cases = <rust.EngineError, EngineFailureKind>{
      const rust.EngineError.notFound(): EngineFailureKind.notFound,
      const rust.EngineError.wrongKey(): EngineFailureKind.wrongKey,
      const rust.EngineError.corrupted(): EngineFailureKind.corrupted,
      const rust.EngineError.unsupportedVersion(version: 9): EngineFailureKind.unsupported,
      const rust.EngineError.capacityExceeded(needed: 9, available: 1): EngineFailureKind.capacityExceeded,
      const rust.EngineError.unsupported(feature: 'audio'): EngineFailureKind.unsupported,
      const rust.EngineError.invalidInput(reason: 'x'): EngineFailureKind.invalidInput,
      const rust.EngineError.unreadableMedia(): EngineFailureKind.unreadable,
    };
    cases.forEach((e, kind) => expect(RustEngine.mapError(e).kind, kind));
    expect(RustEngine.mapError(const rust.EngineError.capacityExceeded(needed: 9, available: 1)).toString(), contains('9/1'));
  });

  test('every Rust channel and verdict maps one to one', () {
    expect(rust.ShareChannel.values.map(RustEngine.mapChannel).toSet(), ShareChannel.values.toSet());
    expect(rust.ShareVerdict.values.map(RustEngine.mapVerdict).toSet(), ShareVerdict.values.toSet());
  });
}
