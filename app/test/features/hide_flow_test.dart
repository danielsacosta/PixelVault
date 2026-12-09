import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/features/hide/domain/hide_flow.dart';

void main() {
  const caps = {LockType.open: 5, LockType.password: 5, LockType.recipient: 3};
  const s0 = HideState(format: MediaFormat.image, capacities: caps);

  test('message step needs a photo first', () {
    const noPhoto = HideState(format: MediaFormat.image);
    expect(noPhoto.hasPhoto, isFalse);
    expect(noPhoto.copyWith(message: 'hola').canAdvance, isFalse);
    expect(noPhoto.copyWith(capacities: {LockType.open: 9}, message: 'hola').canAdvance, isTrue);
  });

  test('message step needs non-blank text within capacity', () {
    expect(s0.canAdvance, isFalse);
    expect(s0.copyWith(message: '   ').canAdvance, isFalse);
    expect(s0.copyWith(message: 'toolong').canAdvance, isFalse);
    expect(s0.copyWith(message: 'toolong').remaining, -2);
    expect(s0.copyWith(message: 'hi').next().step, HideStep.lock);
    expect(s0.next(), same(s0));
  });

  test('lock carousel wraps both ways', () {
    expect(s0.rotateLock(-1).lock.type, LockType.shares);
    expect(s0.rotateLock(lockOptions.length).lockIndex, 0);
  });

  test('lock step: open passes, password needs a key, future locks are blocked', () {
    final atLock = s0.copyWith(message: 'hi', step: HideStep.lock);
    expect(atLock.canAdvance, isTrue);
    expect(atLock.lockChoice(), isA<OpenLock>());
    final pw = atLock.rotateLock(1);
    expect(pw.canAdvance, isFalse);
    final ready = pw.copyWith(password: 'k', hint: 'h');
    expect(ready.canAdvance, isTrue);
    expect((ready.lockChoice() as PasswordLock).hint, 'h');
    for (var i = 3; i < lockOptions.length; i++) {
      expect(atLock.rotateLock(i).canAdvance, isFalse);
    }
  });

  test('capacity counts UTF-8 bytes and the hint', () {
    final s = s0.copyWith(message: 'ñañ');
    expect(s.messageBytes, 5);
    expect(s.remaining, 0);
    final withHint = s.copyWith(step: HideStep.lock).rotateLock(1).copyWith(password: 'k', hint: 'é');
    expect(withHint.remaining, -2);
    expect(withHint.canAdvance, isFalse);
  });

  test('solo para needs someone and room', () {
    final atLock = s0.copyWith(message: 'hi', step: HideStep.lock).rotateLock(2);
    expect(atLock.lock.type, LockType.recipient);
    expect(atLock.canAdvance, isFalse);
    final bea = Recipient(id: 'c1', name: 'Bea', public: Uint8List(32));
    final ready = atLock.copyWith(recipient: bea);
    expect(ready.canAdvance, isTrue);
    expect((ready.lockChoice() as RecipientLock).public, bea.public);
    expect(ready.copyWith(message: 'hola').canAdvance, isFalse, reason: 'recipient capacity is 3');
  });

  test('seal and done never advance by next()', () {
    for (final st in [HideStep.seal, HideStep.done]) {
      expect(s0.copyWith(message: 'a', step: st).canAdvance, isFalse);
    }
  });

  test('copyWith error handling', () {
    final e = s0.copyWith(error: 'x');
    expect(e.copyWith().error, 'x');
    expect(e.copyWith(clearError: true).error, isNull);
  });

  test('Tiempo seals with the squarings it is given and passes the lock step', () {
    final at = s0.copyWith(capacities: {...caps, LockType.timeLock: 5}, message: 'hi', step: HideStep.lock, lockIndex: 3);
    expect(at.lock.type, LockType.timeLock);
    expect(at.canAdvance, isTrue);
    expect((at.lockChoice(squarings: 42) as TimeLock).squarings, 42);
    expect(at.time.label, '1 hora');
    expect(at.copyWith(timeIndex: 3).time.seconds, 604800);
  });

  test('work seconds: real, or a second per minute in fast runs', () {
    expect(timeOptions.map((o) => workSeconds(o, fast: false)), [60, 3600, 86400, 604800]);
    expect(timeOptions.map((o) => workSeconds(o, fast: true)), [1, 60, 1440, 10080]);
  });

  test('format words', () {
    expect(MediaFormat.values.map((f) => f.the), ['la foto', 'el audio', 'el video']);
    expect(MediaFormat.audio.pickLabel(chosen: false), 'Elegir audio');
    expect(MediaFormat.image.pickLabel(chosen: true), 'Cambiar foto');
    expect(MediaFormat.image.unreadable(), 'No podemos abrir esa foto. Prueba con otra.');
    expect(MediaFormat.video.unreadable(), 'No podemos abrir ese video. Prueba con otro.');
    expect(MediaFormat.image.tooLong('60'), MediaFormat.image.unreadable());
    expect(MediaFormat.video.tooLong('60'), 'Ese video dura más de 1 minuto. Recórtalo y vuelve a intentar.');
    expect(MediaFormat.audio.tooLong('180'), 'Ese audio dura más de 3 minutos. Recórtalo y vuelve a intentar.');
    expect(MediaFormat.audio.tooLong('600'), 'Ese audio dura más de 10 minutos. Recórtalo y vuelve a intentar.');
    expect(MediaFormat.video.tooLong('600'), 'Ese video dura más de 10 minutos. Recórtalo y vuelve a intentar.');
    expect(MediaFormat.audio.sameAsBefore, 'Suena igual que antes');
    expect(MediaFormat.video.sameAsBefore, 'Se ve igual que antes');
    expect(MediaFormat.image.sendAsFile, 'Donde no sobrevive, mándala como archivo.');
    expect(MediaFormat.audio.sendAsFile, 'Donde no sobrevive, mándalo como archivo.');
  });
}
