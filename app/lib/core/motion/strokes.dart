import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'motion.dart';

/// The pixel strokes every carrier animation is drawn with (photo, sound and
/// film): flat squares, hard frames and scan lines. No curves, no blur.
abstract final class Strokes {
  /// Stable pseudo-random value in [0, 1) for a cell.
  static double hash(int k) {
    final x = math.sin(k * 12.9898 + 78.233) * 43758.5453;
    return x - x.floorToDouble();
  }

  /// Dims everything under the overlay.
  static void veil(Canvas canvas, Size size, double a) {
    if (a <= 0) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.bg.withValues(alpha: clamp01(a)));
  }

  /// A filled block, inset by a pixel so neighbours read as separate blocks.
  static void fill(Canvas canvas, Rect r, Color c, double a) {
    if (a <= 0) return;
    canvas.drawRect(r.deflate(1), Paint()..color = c.withValues(alpha: clamp01(a)));
  }

  /// A hard two-pixel outline.
  static void frame(Canvas canvas, Rect r, Color c, double a, {double width = 2}) {
    if (a <= 0) return;
    canvas.drawRect(
      r,
      Paint()
        ..color = c.withValues(alpha: clamp01(a))
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  /// A dashed outline made of short pixel runs (untouched reference blocks).
  static void dashed(Canvas canvas, Rect r, Color c, double a) {
    if (a <= 0) return;
    final paint = Paint()..color = c.withValues(alpha: clamp01(a));
    const dash = 3.0;
    for (var x = r.left; x < r.right; x += dash * 2) {
      final w = math.min(dash, r.right - x);
      canvas.drawRect(Rect.fromLTWH(x, r.top, w, 1), paint);
      canvas.drawRect(Rect.fromLTWH(x, r.bottom - 1, w, 1), paint);
    }
    for (var y = r.top; y < r.bottom; y += dash * 2) {
      final h = math.min(dash, r.bottom - y);
      canvas.drawRect(Rect.fromLTWH(r.left, y, 1, h), paint);
      canvas.drawRect(Rect.fromLTWH(r.right - 1, y, 1, h), paint);
    }
  }

  /// One bit in flight: a small square.
  static void bit(Canvas canvas, Offset at, double side, Color c, double a) {
    if (a <= 0) return;
    canvas.drawRect(Rect.fromCenter(center: at, width: side, height: side), Paint()..color = c.withValues(alpha: clamp01(a)));
  }

  /// A horizontal reading line at [y] with a glowing trail above it.
  static void scanRow(Canvas canvas, Rect area, double y, double a) {
    if (a <= 0) return;
    final trail = Rect.fromLTRB(area.left, math.max(area.top, y - 24), area.right, y);
    canvas.drawRect(trail, Paint()..shader = _glow(Alignment.topCenter, Alignment.bottomCenter, a).createShader(trail));
    canvas.drawRect(Rect.fromLTWH(area.left, y - 1.5, area.width, 3), Paint()..color = PvColors.accentLight.withValues(alpha: clamp01(a)));
  }

  /// A vertical playhead at [x] with a glowing trail to its left.
  static void scanColumn(Canvas canvas, Rect area, double x, double a) {
    if (a <= 0) return;
    final trail = Rect.fromLTRB(math.max(area.left, x - 28), area.top, x, area.bottom);
    canvas.drawRect(trail, Paint()..shader = _glow(Alignment.centerLeft, Alignment.centerRight, a).createShader(trail));
    canvas.drawRect(Rect.fromLTWH(x - 1.5, area.top, 3, area.height), Paint()..color = PvColors.accentLight.withValues(alpha: clamp01(a)));
  }

  static LinearGradient _glow(Alignment begin, Alignment end, double a) => LinearGradient(
    begin: begin,
    end: end,
    colors: [
      PvColors.accent.withValues(alpha: 0),
      PvColors.accent.withValues(alpha: 0.45 * clamp01(a)),
    ],
  );
}
