import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';

export '../../../core/design/widgets/prism_mark.dart';

/// Decorative halo of 36 pixels with a comet of light. It measures nothing.
///
/// [wave] (0–1) sends a ripple around the ring and lights it up while the
/// prism opens or closes.
class PrismHalo extends StatelessWidget {
  const PrismHalo({super.key, required this.t, required this.radius, this.wave = 0});

  final double t;
  final double radius;
  final double wave;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(radius * 2 + 12), painter: _HaloPainter(t, radius, wave));
}

class _HaloPainter extends CustomPainter {
  _HaloPainter(this.t, this.radius, this.wave);

  final double t;
  final double radius;
  final double wave;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 36;
    final c = size.center(Offset.zero);
    final head = (t * 0.45 % 1) * n;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      final back = ((head - i) % n + n) % n;
      // The ripple starts at the top (where the photo option comes out) and
      // runs down both sides of the ring.
      final fromTop = (i <= n / 2 ? i : n - i) / (n / 2);
      final ripple = wave <= 0 ? 0.0 : math.max(0.0, math.sin(math.pi * (wave * 1.6 - fromTop * 0.6).clamp(0.0, 1.0)));
      final tail = math.max(math.exp(-back / 5), ripple);
      final color = Color.lerp(PvColors.surface3, PvColors.accentLight, tail)!.withValues(alpha: 0.55 + 0.45 * tail);
      final r = radius + math.sin(t * 1.6 + i * 0.35) * 1.5 + ripple * 10;
      canvas.drawRect(Rect.fromCenter(center: c + Offset(math.cos(a), math.sin(a)) * r, width: 10, height: 10), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_HaloPainter old) => old.t != t || old.radius != radius || old.wave != wave;
}
