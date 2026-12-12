import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// The pixel prism: the brand mark and the home's main button.
///
/// [split] (0–1) separates the violet diagonal (the light, the message) from
/// the white block, one step after another, as the prism opens or closes.
class PrismMark extends StatelessWidget {
  const PrismMark({super.key, this.size = 104, this.split = 0});

  final double size;
  final double split;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: PrismPainter(split));
}

class PrismPainter extends CustomPainter {
  PrismPainter(this.split);

  final double split;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 5;
    final white = Paint()..color = PvColors.ink;
    for (var row = 0; row < 5; row++) {
      canvas.drawRect(Rect.fromLTWH(0, row * u, (row + 1) * u, u), white);
      if (row == 4) continue;
      // Each violet step leaves a little after the one above it.
      final s = math.sin(math.pi * ((split * 1.3 - row * 0.1).clamp(0.0, 1.0)));
      final d = s * u * 0.32;
      final violet = Paint()..color = Color.lerp(PvColors.accent, PvColors.accentLight, s)!;
      canvas.drawRect(Rect.fromLTWH((row + 1) * u + d, row * u - d, u, u), violet);
    }
  }

  @override
  bool shouldRepaint(PrismPainter old) => old.split != split;
}
