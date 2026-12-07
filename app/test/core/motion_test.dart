import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/core/motion/motion.dart';

void main() {
  group('helpers', () {
    test('clamp01 and segment', () {
      expect(clamp01(-1), 0);
      expect(clamp01(2), 1);
      expect(segment(0.5, 0.25, 0.75), 0.5);
      expect(segment(0.1, 0.25, 0.75), 0);
      expect(segment(0.9, 0.25, 0.75), 1);
    });

    test('easings keep endpoints and are monotonic', () {
      for (final f in [smooth, easeInOut]) {
        expect(f(0), 0);
        expect(f(1), 1);
        var prev = -1.0;
        for (var t = 0.0; t <= 1; t += 0.05) {
          expect(f(t), greaterThanOrEqualTo(prev));
          prev = f(t);
        }
      }
      expect(easeInOut(0.25), lessThan(0.25));
      expect(lerp(10, 20, 0.5), 15);
    });

    test('motion is real-time unless PV_FAST_MOTION', () {
      expect(PvMotion.speed, PvMotion.fast ? 8 : 1);
      expect(PvMotion.ambient, !PvMotion.fast);
    });
  });

  group('HoldDriver', () {
    double run(HoldDriver d, double seconds, {required bool holding}) {
      for (var t = 0.0; t < seconds; t += 0.016) {
        d.tick(0.016, holding: holding);
      }
      return d.progress;
    }

    test('reaches 1 when held long enough', () {
      final d = HoldDriver(seconds: 2);
      run(d, 6 / PvMotion.speed, holding: true);
      expect(d.done, isTrue);
      expect(d.progress, 1);
    });

    test('decelerates on release and never rewinds', () {
      final d = HoldDriver(seconds: 4);
      final held = run(d, 1 / PvMotion.speed, holding: true);
      final after = run(d, 2 / PvMotion.speed, holding: false);
      expect(after, greaterThanOrEqualTo(held));
      expect(d.velocity, 0);
      expect(run(d, 1, holding: false), after);
    });

    test('clamps large frame gaps', () {
      final d = HoldDriver(seconds: 1)..tick(10, holding: true);
      expect(d.progress, lessThan(0.1));
    });

    test('reset', () {
      final d = HoldDriver(seconds: 1);
      run(d, 1, holding: true);
      d.reset();
      expect((d.progress, d.velocity), (0, 0));
    });
  });
}
