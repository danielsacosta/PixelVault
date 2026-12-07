import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/features/hide/domain/hide_flow.dart';

void main() {
  const s0 = HideState(format: MediaFormat.image, capacity: 5);

  test('message step needs a photo first', () {
    const noPhoto = HideState(format: MediaFormat.image);
    expect(noPhoto.hasPhoto, isFalse);
    expect(noPhoto.copyWith(message: 'hola').canAdvance, isFalse);
    expect(noPhoto.copyWith(capacity: 9, message: 'hola').canAdvance, isTrue);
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
    for (var i = 2; i < lockOptions.length; i++) {
      expect(atLock.rotateLock(i).canAdvance, isFalse);
    }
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
