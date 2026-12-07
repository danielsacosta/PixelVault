import 'dart:math' as math;
import 'dart:typed_data';

import '../engine/engine_gateway.dart';

/// Procedural pixel-art "photo" used as cover until the media picker lands
/// (spec/08-roadmap.md, M2). Deterministic for tests.
PvImage demoCover({int width = 640, int height = 480, int seed = 1}) {
  final px = Uint8List(width * height * 4);
  var s = seed * 7919 + 13;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      s = (s * 1103515245 + 12345) & 0x7fffffff;
      final n = (s >> 16) % 18;
      final fx = x / width, fy = y / height;
      final horizon = 0.55 + 0.08 * math.sin(fx * 9 + seed);
      int r, g, b;
      if (fy < horizon) {
        r = (56 + 40 * fy + n).round();
        g = (52 + 34 * fy + n).round();
        b = (74 + 50 * fy + n).round();
        final sun = math.sqrt(math.pow(fx - 0.72, 2) + math.pow(fy - 0.25, 2));
        if (sun < 0.07) {
          r = 201 - n;
          g = 194 - n;
          b = 176 - n;
        }
      } else {
        r = (35 + 20 * fy + n).round();
        g = (32 + 18 * fy + n).round();
        b = (48 + 22 * fy + n).round();
      }
      final i = (y * width + x) * 4;
      px[i] = r.clamp(0, 255);
      px[i + 1] = g.clamp(0, 255);
      px[i + 2] = b.clamp(0, 255);
      px[i + 3] = 255;
    }
  }
  return PvImage(width: width, height: height, rgba: px);
}
