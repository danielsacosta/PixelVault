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
    expect(atLock.lockChoice, isA<OpenLock>());
    final pw = atLock.rotateLock(1);
    expect(pw.canAdvance, isFalse);
    final ready = pw.copyWith(password: 'k', hint: 'h');
    expect(ready.canAdvance, isTrue);
    expect((ready.lockChoice as PasswordLock).hint, 'h');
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
    expect((ready.lockChoice as RecipientLock).public, bea.public);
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
}
