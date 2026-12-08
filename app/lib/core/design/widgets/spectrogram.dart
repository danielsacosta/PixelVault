import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// An audio clip drawn as pixel blocks: time left to right, low bands at the
/// bottom, louder is brighter. What the carrier view shows for audio.
class Spectrogram extends StatelessWidget {
  const Spectrogram({super.key, required this.levels, required this.columns, required this.rows});

  /// [columns] × [rows] levels (0–255), column by column, low band first.
  final Uint8List levels;
  final int columns;
  final int rows;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: SpectrogramPainter(levels: levels, columns: columns, rows: rows),
  );
}

class SpectrogramPainter extends CustomPainter {
  const SpectrogramPainter({required this.levels, required this.columns, required this.rows});

  final Uint8List levels;
  final int columns;
  final int rows;

  /// The colour of one cell: from the background up to the accent.
  static Color shade(int level) {
    final v = level / 255;
    return v < 0.6 ? Color.lerp(PvColors.surface1, PvColors.accent, v / 0.6)! : Color.lerp(PvColors.accent, PvColors.accentLight, (v - 0.6) / 0.4)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.surface1);
    if (columns == 0 || rows == 0 || levels.length < columns * rows) return;
    final w = size.width / columns, h = size.height / rows;
    final paint = Paint();
    for (var c = 0; c < columns; c++) {
      for (var r = 0; r < rows; r++) {
        paint.color = shade(levels[c * rows + r]);
        // A one-pixel gap keeps the blocks readable as blocks.
        canvas.drawRect(Rect.fromLTWH(c * w, size.height - (r + 1) * h, w - 1, h - 1), paint);
      }
    }
  }

  @override
  bool shouldRepaint(SpectrogramPainter old) => old.levels != levels || old.columns != columns || old.rows != rows;
}
