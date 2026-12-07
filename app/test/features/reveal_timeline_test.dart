import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/features/reveal/domain/reveal_timeline.dart';

void main() {
  const data = RevealData(message: 'hola mundo', hint: '', lock: LockType.open, bitsRead: 4800, bytesCorrected: 3);

  test('phases overlap and steps advance with progress', () {
    for (var i = 1; i < revealPhases.length; i++) {
      expect(revealPhases[i].$1, lessThan(revealPhases[i - 1].$2));
    }
    expect(revealFrame(p: 0, format: MediaFormat.image, data: data).step, 0);
    expect(revealFrame(p: 0.3, format: MediaFormat.image, data: data).step, 1);
    expect(revealFrame(p: 0.6, format: MediaFormat.image, data: data).step, 2);
    expect(revealFrame(p: 0.8, format: MediaFormat.image, data: data).step, 3);
    expect(revealFrame(p: 1, format: MediaFormat.image, data: data).step, 4);
  });

  test('no letter is shown before the wait cap', () {
    final f = revealFrame(p: revealWaitCap, format: MediaFormat.image, data: data);
    expect(f.text.replaceAll(RegExp('[· ]'), ''), isEmpty);
    expect(f.cardOpacity, 0);
  });

  test('full progress shows the whole message', () {
    final f = revealFrame(p: 1, format: MediaFormat.audio, data: data);
    expect(f.text, 'hola mundo');
    expect(f.counter, 'Mensaje completo');
    expect(f.cardOpacity, 1);
    expect(f.fills, everyElement(1.0));
  });

  test('counters use real engine numbers', () {
    expect(revealFrame(p: 0.24, format: MediaFormat.video, data: data).counter, contains('de 4800'));
    expect(revealFrame(p: 0.67, format: MediaFormat.video, data: data).counter, 'Bytes reparados 3 de 3');
    expect(revealFrame(p: 0.85, format: MediaFormat.image, data: data).counter, startsWith('Letras'));
  });

  test('mid-decrypt scrambles and works without data', () {
    final mid = revealFrame(p: 0.75, format: MediaFormat.image, data: data, tick: 7);
    expect(mid.text.length, data.message.length);
    expect(revealFrame(p: 0.5, format: MediaFormat.image).text, isEmpty);
    for (final f in MediaFormat.values) {
      expect(revealLabels(f), hasLength(4));
      expect(revealCaptions(f), hasLength(5));
    }
  });
}
