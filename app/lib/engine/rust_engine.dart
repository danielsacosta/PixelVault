import 'dart:typed_data';

import '../src/rust/api/engine.dart' as rust;
import 'engine_gateway.dart';

/// [EngineGateway] backed by the Rust engine through flutter_rust_bridge.
class RustEngine implements EngineGateway {
  const RustEngine();

  @override
  int capacityImage(int width, int height) => rust.capacityImage(width: width, height: height);

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock) => _guard(() async {
    final out = await rust.sealImage(
      width: cover.width,
      height: cover.height,
      rgba: cover.rgba,
      message: message,
      lock: switch (lock) {
        OpenLock() => const rust.SealLock.open(),
        PasswordLock(:final password, :final hint) => rust.SealLock.password(password: password, hint: hint),
      },
    );
    return PvImage(width: cover.width, height: cover.height, rgba: Uint8List.fromList(out));
  });

  @override
  Future<Inspection> inspectImage(PvImage image) => _guard(() async {
    final i = await rust.inspectImage(width: image.width, height: image.height, rgba: image.rgba);
    return Inspection(lock: mapLock(i.lock), hint: i.hint);
  });

  @override
  Future<RevealData> revealImage(PvImage image, {String? password}) => _guard(() async {
    final r = await rust.revealImage(width: image.width, height: image.height, rgba: image.rgba, password: password);
    return RevealData(message: r.message, hint: r.hint, lock: mapLock(r.lock), bitsRead: r.bitsRead, bytesCorrected: r.bytesCorrected);
  });

  static LockType mapLock(rust.FoundLock l) => switch (l) {
    rust.FoundLock.open => LockType.open,
    rust.FoundLock.password => LockType.password,
    rust.FoundLock.recipient => LockType.recipient,
    rust.FoundLock.timeLock => LockType.timeLock,
    rust.FoundLock.shares => LockType.shares,
  };

  static EngineFailure mapError(rust.EngineError e) => switch (e) {
    rust.EngineError_NotFound() => const EngineFailure(EngineFailureKind.notFound),
    rust.EngineError_WrongKey() => const EngineFailure(EngineFailureKind.wrongKey),
    rust.EngineError_Corrupted() => const EngineFailure(EngineFailureKind.corrupted),
    rust.EngineError_UnsupportedVersion(:final version) => EngineFailure(EngineFailureKind.unsupported, 'version $version'),
    rust.EngineError_CapacityExceeded(:final needed, :final available) => EngineFailure(EngineFailureKind.capacityExceeded, '$needed/$available'),
    rust.EngineError_Unsupported(:final feature) => EngineFailure(EngineFailureKind.unsupported, feature),
    rust.EngineError_InvalidInput(:final reason) => EngineFailure(EngineFailureKind.invalidInput, reason),
  };

  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on rust.EngineError catch (e) {
      throw mapError(e);
    }
  }
}
