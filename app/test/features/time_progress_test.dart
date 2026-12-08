import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/features/reveal/domain/time_progress.dart';

void main() {
  test('fraction, percent and seconds left', () {
    const p = TimeProgress(done: 250, total: 1000, perSecond: 10);
    expect((p.fraction, p.percent, p.secondsLeft), (0.25, 25, 75));
    expect(p.copyWith(done: 999).percent, 99);
    expect(p.copyWith(done: 1000).percent, 100);
    expect(p.copyWith(done: 2000).secondsLeft, 0);
    expect(const TimeProgress(done: 0, total: 0, perSecond: 0).fraction, 1);
    expect(const TimeProgress(done: 0, total: 9, perSecond: 0).secondsLeft, 0);
  });

  test('the wait reads in the largest unit that fits', () {
    expect(waitWords(0), 'menos de un minuto');
    expect(waitWords(59), 'menos de un minuto');
    expect(waitWords(60), '1 minuto');
    expect(waitWords(61), '2 minutos');
    expect(waitWords(3600), '1 hora');
    expect(waitWords(3601), '2 horas');
    expect(waitWords(47 * 3600), '47 horas');
    expect(waitWords(48 * 3600 + 1), '3 días');
    expect(waitWords(86400 * 7), '7 días');
    expect(const TimeProgress(done: 0, total: 600, perSecond: 1).remaining, 'Falta 10 minutos');
  });
}
