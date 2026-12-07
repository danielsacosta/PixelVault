import 'dart:typed_data';

import 'engine_gateway.dart';

/// Deterministic in-memory engine for widget tests and previews.
/// It "hides" by remembering the message for the returned pixel buffer.
class FakeEngine implements EngineGateway {
  FakeEngine({this.capacity = 369, this.delay = Duration.zero});

  final int capacity;
  final Duration delay;
  final _store = <Uint8List, (String, LockChoice)>{};
  int sealCalls = 0;

  @override
  int capacityImage(int width, int height) => capacity;

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock) async {
    await Future<void>.delayed(delay);
    if (message.isEmpty) throw const EngineFailure(EngineFailureKind.invalidInput, 'empty message');
    if (message.length > capacity) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    sealCalls++;
    final out = Uint8List.fromList(cover.rgba);
    _store[out] = (message, lock);
    return PvImage(width: cover.width, height: cover.height, rgba: out);
  }

  (String, LockChoice) _find(PvImage image) => _store[image.rgba] ?? (throw const EngineFailure(EngineFailureKind.notFound));

  @override
  Future<Inspection> inspectImage(PvImage image) async {
    final (_, lock) = _find(image);
    return switch (lock) {
      OpenLock() => const Inspection(lock: LockType.open, hint: ''),
      PasswordLock(:final hint) => Inspection(lock: LockType.password, hint: hint),
    };
  }

  @override
  Future<RevealData> revealImage(PvImage image, {String? password}) async {
    await Future<void>.delayed(delay);
    final (message, lock) = _find(image);
    if (lock is PasswordLock && lock.password != password) throw const EngineFailure(EngineFailureKind.wrongKey);
    return RevealData(
      message: message,
      hint: lock is PasswordLock ? lock.hint : '',
      lock: lock is PasswordLock ? LockType.password : LockType.open,
      bitsRead: 4800,
      bytesCorrected: 2,
    );
  }
}
