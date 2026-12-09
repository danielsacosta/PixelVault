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
    expect((await e.revealImage(sealed, const Unlock())).message, 'hola');
    expect(e.sealCalls, 1);
  });

  test('password lock checks the key and exposes the hint', () async {
    final e = FakeEngine();
    final sealed = await e.sealImage(cover, 'x', const PasswordLock(password: 'k', hint: 'h'));
    final info = await e.inspectImage(sealed);
    expect((info.lock, info.hint), (LockType.password, 'h'));
    await expectLater(
      e.revealImage(sealed, const Unlock(password: 'no')),
      throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.wrongKey)),
    );
    expect((await e.revealImage(sealed, const Unlock(password: 'k'))).lock, LockType.password);
  });

  test('errors: empty, too long, not found', () async {
    final e = FakeEngine(capacity: 3);
    await expectLater(e.sealImage(cover, '', const OpenLock()), throwsA(isA<EngineFailure>()));
    await expectLater(
      e.sealImage(cover, 'long', const OpenLock()),
      throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.capacityExceeded)),
    );
    await expectLater(e.revealImage(cover, const Unlock()), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.notFound)));
    expect(e.messageCapacity(1, 1, LockType.open), 3);
  });

  test('files: a sealed image survives encode and decode', () async {
    final e = FakeEngine();
    final cover = await e.prepareCover(FakeEngine.photo(width: 32, height: 16));
    expect((cover.width, cover.height), (32, 16));
    final sealed = await e.sealImage(cover, 'viaja', const OpenLock());
    final file = await e.encodePng(sealed);
    expect((await e.revealImage(await e.decodeImage(file), const Unlock())).message, 'viaja');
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

  test('media kind reads the fake magic bytes', () async {
    final e = FakeEngine();
    expect(e.mediaKind(FakeEngine.photo()), MediaFormat.image);
    expect(e.mediaKind(FakeEngine.audio()), MediaFormat.audio);
    expect(e.mediaKind(FakeEngine.video()), MediaFormat.video);
    expect(e.mediaKind(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
  });

  test('audio: info, capacity per lock, seal, inspect, reveal, survival', () async {
    final e = FakeEngine();
    final file = FakeEngine.audio(seconds: 20, rate: 8000);
    final clip = await e.audioInfo(file);
    expect((clip.rate, clip.frames, clip.durationMs), (8000, 160000, 20000));
    expect(clip.level(1, 0), clip.spectrum[clip.rows]);
    expect(e.audioMessageCapacity(clip, LockType.open), 80);
    expect(e.audioMessageCapacity(clip, LockType.open, hintBytes: 3, senderNameBytes: 2), 80 - 3 - 35);
    expect(e.audioMessageCapacity(clip, LockType.recipient), 80 - 96);
    expect(e.audioMessageCapacity(clip, LockType.shares), 0);
    final sealed = await e.sealAudio(file, 'suena', const PasswordLock(password: 'k', hint: 'h'));
    expect(e.mediaKind(sealed), MediaFormat.audio);
    expect((await e.inspectAudio(sealed)).hint, 'h');
    expect((await e.revealAudio(sealed, const Unlock(password: 'k'))).message, 'suena');
    expect(await e.audioSurvival(sealed), e.clipSurvival);
    await expectLater(e.inspectAudio(file), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.notFound)));
    await expectLater(e.audioInfo(FakeEngine.video()), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.unreadable)));
    await expectLater(e.audioInfo(FakeEngine.audio(seconds: 601)), throwsA(isA<EngineFailure>().having((f) => f.detail, 'detail', '600')));
    await expectLater(
      e.sealAudio(FakeEngine.audio(seconds: 1), 'no cabe', const OpenLock()),
      throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.capacityExceeded)),
    );
  });

  test('video: info, capacity, seal, reveal, survival', () async {
    final e = FakeEngine();
    final file = FakeEngine.video(width: 640, height: 352, frames: 90);
    final clip = await e.videoInfo(file);
    expect((clip.width, clip.height, clip.frames, clip.durationMs, clip.hasAudio), (640, 352, 90, 3000, true));
    expect(e.videoMessageCapacity(clip, LockType.open), 30 * 80 * 44 ~/ 32);
    expect(e.videoMessageCapacity(clip, LockType.timeLock), 30 * 80 * 44 ~/ 32 - FakeEngine.timeOverhead);
    final sealed = await e.sealVideo(file, 'se ve', const OpenLock());
    expect((await e.inspectVideo(sealed)).lock, LockType.open);
    expect((await e.revealVideo(sealed, const Unlock())).message, 'se ve');
    expect(await e.videoSurvival(sealed), e.clipSurvival);
    await expectLater(e.videoInfo(FakeEngine.video(frames: 30 * 601)), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.tooLong)));
  });

  test('Tiempo: the puzzle opens only with the right count of steps', () async {
    final e = FakeEngine(squaringsPerSecond: 10);
    final n = await e.timeLockSquarings(3);
    expect(n, 30);
    final sealed = await e.sealVideo(FakeEngine.video(), 'espera', TimeLock(squarings: n));
    final puzzle = (await e.inspectVideo(sealed)).time!;
    expect(puzzle.squarings, 30);
    var x = await e.timeLockStep(puzzle.modulus, null, 20);
    await expectLater(e.revealVideo(sealed, Unlock(time: x)), throwsA(isA<EngineFailure>().having((f) => f.kind, 'kind', EngineFailureKind.wrongKey)));
    x = await e.timeLockStep(puzzle.modulus, x, 10);
    expect((await e.revealVideo(sealed, Unlock(time: x))).message, 'espera');
    expect(e.timeSteps, [20, 10]);
    await expectLater(e.timeLockStep(Uint8List(0), null, 1), throwsA(isA<EngineFailure>()));
  });
}
