/// Motion helpers from `spec/05-design-system.md#movimiento`.
///
/// All animation in PixelVault is a function of one continuous progress value
/// `p ∈ [0, 1]`. These pure helpers turn `p` into overlapping, eased phases.
library;

import 'dart:math' as math;

/// Global motion speed. E2E runs pass `--dart-define=PV_FAST_MOTION=true`
/// so long holds finish quickly without changing any logic.
abstract final class PvMotion {
  static const bool fast = bool.fromEnvironment('PV_FAST_MOTION');
  static double get speed => fast ? 8 : 1;

  /// Ambient loops (halo, floating). Off in tests so frames can settle.
  static bool get ambient => !fast;

  /// Seconds a full reveal takes while holding.
  static const double revealSeconds = 9;

  /// Seconds a full seal takes while holding.
  static const double sealSeconds = 3.2;
}

double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

/// Local progress of [x] inside the window [a, b].
double segment(double x, double a, double b) => clamp01((x - a) / (b - a));

/// Smoothstep easing.
double smooth(double t) => t * t * (3 - 2 * t);

/// Cubic ease in-out.
double easeInOut(double t) => t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

double lerp(double a, double b, double t) => a + (b - a) * t;

/// Integrates a hold gesture into progress with eased velocity:
/// it ramps up while held, decelerates smoothly on release and never rewinds.
class HoldDriver {
  HoldDriver({required this.seconds});

  /// Seconds to go from 0 to 1 at full speed.
  final double seconds;
  double progress = 0;
  double velocity = 0;

  bool get done => progress >= 1;

  /// Advances by [dt] seconds. Returns the new progress.
  double tick(double dt, {required bool holding}) {
    final step = math.min(dt, 0.05) * PvMotion.speed;
    final target = holding && !done ? 1 / seconds : 0.0;
    velocity += (target - velocity) * math.min(1, step * (holding ? 3.5 : 6));
    if (!holding && velocity < 0.0004) velocity = 0;
    progress = math.min(1, progress + velocity * step);
    return progress;
  }

  void reset() {
    progress = 0;
    velocity = 0;
  }
}
