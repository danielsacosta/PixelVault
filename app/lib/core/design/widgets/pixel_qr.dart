import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'pixel_box.dart';

/// A QR code drawn as what it is: pixels. Dark modules on a light card with a
/// quiet zone, so any camera reads it.
class PixelQr extends StatelessWidget {
  const PixelQr({super.key, required this.size, required this.dark});

  /// Modules per side.
  final int size;

  /// Whether module (x, y) is dark.
  final bool Function(int x, int y) dark;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: PixelBox(
      color: PvColors.ink,
      step: 6,
      child: CustomPaint(painter: _QrPainter(size, dark)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.n, this.dark);

  final int n;
  final bool Function(int x, int y) dark;
  static const _quiet = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = (size.shortestSide / (n + _quiet * 2)).floorToDouble();
    final origin = Offset((size.width - cell * n) / 2, (size.height - cell * n) / 2);
    final paint = Paint()..color = PvColors.bg;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (dark(x, y)) canvas.drawRect(Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.n != n || old.dark != dark;
}
