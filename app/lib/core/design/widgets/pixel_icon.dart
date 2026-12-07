import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// 8×8 pixel icons defined as rectangles `[x, y, w, h]`.
abstract final class PixelIcons {
  static const arrowLeft = [
    [3, 0, 2, 2],
    [1, 2, 2, 2],
    [0, 3, 8, 2],
    [1, 4, 2, 2],
    [3, 6, 2, 2],
  ];
  static const image = [
    [0, 1, 8, 1],
    [0, 6, 8, 1],
    [0, 1, 1, 6],
    [7, 1, 1, 6],
    [3, 4, 2, 1],
  ];
  static const audio = [
    [0, 3, 1, 2],
    [2, 1, 1, 6],
    [4, 2, 1, 4],
    [6, 0, 1, 8],
  ];
  static const video = [
    [0, 1, 6, 6],
    [6, 2, 1, 4],
    [7, 1, 1, 6],
  ];
  static const person = [
    [2, 0, 4, 4],
    [1, 5, 6, 3],
  ];
  static const lockOpen = [
    [1, 3, 6, 5],
    [1, 0, 2, 1],
    [1, 0, 1, 3],
  ];
  static const lockKey = [
    [1, 4, 6, 4],
    [2, 0, 4, 1],
    [2, 0, 1, 4],
    [5, 0, 1, 4],
  ];
  static const hourglass = [
    [1, 0, 6, 1],
    [1, 7, 6, 1],
    [2, 1, 4, 2],
    [3, 3, 2, 2],
    [2, 5, 4, 2],
  ];
  static const parts = [
    [0, 0, 3, 3],
    [5, 0, 3, 3],
    [0, 5, 3, 3],
    [5, 5, 3, 3],
  ];
  static const info = [
    [3, 0, 2, 5],
    [3, 6, 2, 2],
  ];
  static const scan = [
    [0, 0, 3, 1],
    [0, 0, 1, 3],
    [5, 0, 3, 1],
    [7, 0, 1, 3],
    [0, 7, 3, 1],
    [0, 5, 1, 3],
    [5, 7, 3, 1],
    [7, 5, 1, 3],
    [3, 3, 2, 2],
  ];
  static const share = [
    [3, 0, 2, 5],
    [1, 2, 2, 1],
    [5, 2, 2, 1],
    [2, 1, 1, 1],
    [5, 1, 1, 1],
    [0, 4, 1, 4],
    [7, 4, 1, 4],
    [0, 7, 8, 1],
  ];
  static const trash = [
    [0, 1, 8, 1],
    [3, 0, 2, 1],
    [1, 2, 1, 6],
    [6, 2, 1, 6],
    [1, 7, 6, 1],
    [3, 3, 1, 3],
    [4, 3, 1, 3],
  ];
  static const check = [
    [0, 4, 2, 2],
    [2, 5, 2, 2],
    [4, 3, 2, 2],
    [6, 1, 2, 2],
  ];
  static const cross = [
    [0, 0, 2, 2],
    [6, 0, 2, 2],
    [2, 2, 4, 4],
    [0, 6, 2, 2],
    [6, 6, 2, 2],
  ];
  static const vault = [
    [0, 1, 8, 2],
    [0, 4, 8, 4],
    [3, 5, 2, 1],
  ];
}

class PixelIcon extends StatelessWidget {
  const PixelIcon(this.rects, {super.key, this.size = 18, this.color = PvColors.ink});

  final List<List<int>> rects;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _PixelIconPainter(rects, color));
  }
}

class _PixelIconPainter extends CustomPainter {
  _PixelIconPainter(this.rects, this.color);

  final List<List<int>> rects;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 8;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (final r in rects) {
      canvas.drawRect(Rect.fromLTWH(r[0] * u, r[1] * u, r[2] * u, r[3] * u), paint);
    }
  }

  @override
  bool shouldRepaint(_PixelIconPainter old) => old.rects != rects || old.color != color;
}
