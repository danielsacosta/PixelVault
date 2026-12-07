import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';

/// The pixel prism: the brand mark and the home's main button.
class PrismMark extends StatelessWidget {
  const PrismMark({super.key, this.size = 104});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _PrismPainter());
}

class _PrismPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 5;
    final white = Paint()..color = PvColors.ink;
    final violet = Paint()..color = PvColors.accent;
    for (var row = 0; row < 5; row++) {
      canvas.drawRect(Rect.fromLTWH(0, row * u, (row + 1) * u, u), white);
      if (row < 4) canvas.drawRect(Rect.fromLTWH((row + 1) * u, row * u, u, u), violet);
    }
  }

  @override
  bool shouldRepaint(_PrismPainter oldDelegate) => false;
}

/// Decorative halo of 36 pixels with a comet of light. It measures nothing.
class PrismHalo extends StatelessWidget {
  const PrismHalo({super.key, required this.t, required this.radius});

  final double t;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(radius * 2 + 12), painter: _HaloPainter(t, radius));
}

class _HaloPainter extends CustomPainter {
  _HaloPainter(this.t, this.radius);

  final double t;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 36;
    final c = size.center(Offset.zero);
    final head = (t * 0.45 % 1) * n;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      final back = ((head - i) % n + n) % n;
      final tail = math.exp(-back / 5);
      final color = Color.lerp(PvColors.surface3, PvColors.accentLight, tail)!.withValues(alpha: 0.55 + 0.45 * tail);
      final r = radius + math.sin(t * 1.6 + i * 0.35) * 1.5;
      canvas.drawRect(Rect.fromCenter(center: c + Offset(math.cos(a), math.sin(a)) * r, width: 10, height: 10), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_HaloPainter old) => old.t != t || old.radius != radius;
}
