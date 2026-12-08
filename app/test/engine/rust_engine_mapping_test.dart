import 'dart:typed_data';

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
      const rust.EngineError.notForYou(): EngineFailureKind.notForYou,
      const rust.EngineError.tooLong(maxSeconds: 60): EngineFailureKind.tooLong,
    };
    cases.forEach((e, kind) => expect(RustEngine.mapError(e).kind, kind));
    expect(RustEngine.mapError(const rust.EngineError.capacityExceeded(needed: 9, available: 1)).toString(), contains('9/1'));
  });

  test('every Rust channel and verdict maps one to one', () {
    expect(rust.ShareChannel.values.map(RustEngine.mapChannel).toSet(), ShareChannel.values.toSet());
    expect(rust.ShareVerdict.values.map(RustEngine.mapVerdict).toSet(), ShareVerdict.values.toSet());
  });

  test('locks and unlocks go to Rust as they are', () {
    final key = Uint8List.fromList([1, 2]);
    expect(RustEngine.sealLock(const OpenLock()), const rust.SealLock.open());
    expect(RustEngine.sealLock(const PasswordLock(password: 'k', hint: 'h')), const rust.SealLock.password(password: 'k', hint: 'h'));
    expect(RustEngine.sealLock(RecipientLock(public: key)), isA<rust.SealLock_Recipient>().having((l) => l.public, 'public', key));
    expect(RustEngine.sealLock(const TimeLock(squarings: 9)), rust.SealLock.time(squarings: BigInt.from(9)));
    final u = RustEngine.unlockWith(Unlock(password: 'k', identity: key, time: key));
    expect((u.password, u.identity, u.time), ('k', key, key));
    expect(LockType.values.map((l) => RustEngine.mapLock(RustEngine.foundLock(l))), LockType.values);
    expect(RustEngine.mapError(const rust.EngineError.tooLong(maxSeconds: 60)).detail, '60');
  });

  test('inspection, reveal and survival come back as Dart types', () {
    final puzzle = rust.TimePuzzle(modulus: Uint8List.fromList([7]), squarings: BigInt.from(500));
    final i = RustEngine.mapInspection(rust.InspectResult(lock: rust.FoundLock.timeLock, hint: '', time: puzzle));
    expect((i.lock, i.time?.squarings), (LockType.timeLock, 500));
    expect(i.time?.modulus, [7]);
    expect(RustEngine.mapInspection(const rust.InspectResult(lock: rust.FoundLock.open, hint: 'h')).time, isNull);
    final r = RustEngine.mapReveal(
      rust.RevealResult(
        message: 'm',
        hint: 'h',
        lock: rust.FoundLock.recipient,
        sender: rust.RevealSender(public: Uint8List.fromList([3]), name: 'Ana', verified: true),
        blocksRead: 1,
        bitsRead: 2,
        bytesCorrected: 3,
      ),
    );
    expect((r.message, r.lock, r.bitsRead, r.bytesCorrected, r.sender?.name, r.sender?.verified), ('m', LockType.recipient, 2, 3, 'Ana', true));
    final s = RustEngine.mapSurvival(const [rust.ChannelSurvival(channel: rust.ShareChannel.direct, verdict: rust.ShareVerdict.compressed)]);
    expect((s.single.channel, s.single.verdict), (ShareChannel.direct, ShareVerdict.compressed));
  });

  test('audio and video clips come back as Dart types', () {
    final a = RustEngine.mapAudio(
      rust.AudioClip(
        rate: 48000,
        channels: 2,
        frames: BigInt.from(96000),
        durationMs: BigInt.from(2000),
        spectrum: Uint8List.fromList([1, 2, 3, 4]),
        columns: 2,
        rows: 2,
      ),
    );
    expect((a.rate, a.channels, a.frames, a.durationMs, a.level(1, 0)), (48000, 2, 96000, 2000, 3));
    final v = RustEngine.mapVideo(
      rust.VideoClip(
        width: 640,
        height: 352,
        frames: 90,
        durationMs: BigInt.from(3000),
        hasAudio: true,
        poster: rust.ImageData(width: 1, height: 1, rgba: Uint8List(4)),
      ),
    );
    expect((v.width, v.height, v.frames, v.durationMs, v.hasAudio, v.poster.width), (640, 352, 90, 3000, true, 1));
  });
}
