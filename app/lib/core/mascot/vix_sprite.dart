import 'package:material_ui/material_ui.dart';

/// Vix (internal name, never shown in the app): a pixel sheet ghost.
/// Pixel data and rules come from `spec/05-design-system.md#mascota`.
enum VixMood { idle, curious, happy, shy, shine, sleep }

abstract final class VixArt {
  static const rows = [
    '..............xxxx......',
    '............xxxxxxxx....',
    '...........xxxxxxxxxx...',
    '..........xxxxxxxxxxxx..',
    '..........xxxxxxxxxxxx..',
    '.........xxxxxxxxxxxxx..',
    '.........xxxxxxxxxxxxx..',
    '........xxxxxxxxxxxxxx..',
    '........xxxxxxxxxxxxxx..',
    '.......xxxxxxxxxxxxxxx..',
    '......xxxxxxxxxxxdxxxx..',
    '.....xxxxxxxxxxxxdxxxx..',
    '....xxxxxxxxxdxxxdxxxx..',
    '..xxxxxxxxxdxxxdxxxxxx..',
    '.xxxxxxdxxxxdxxxdxxxxx..',
    '.xxxxxxdxxxdxxxxdxxxx...',
    '..xxxxdxxxxdxxxdxxxxx...',
    '....xxxxxxdxxxxdxxxxx...',
    '......xxxxx.xxxxx.xxx...',
    '.......xxx...xxx...x....',
  ];
  static const skirtB = ['.....xxxxxx.xxxx.xxxx...', '......xxx....xx...xx....'];
  static const eyeY = 4, eyeL = 14, eyeR = 18;

  static const body = Color(0xFFF4F2FA);
  static const fold = Color(0xFFCFCBEA);
  static const shade = Color(0xFFB3ACDB);
  static const light = Color(0xFFFFFFFF);
  static const outline = Color(0xFF4A3F78);
  static const eye = Color(0xFF1E1530);

  /// Eye patterns: `e` dark, `w` highlight. Left eye is the near (wider) one.
  static const eyes = <VixMood, (List<String>, List<String>)>{
    VixMood.idle: (['.ee', 'ewe', 'eee', '.ee'], ['.e', 'ee', 'ee', '.e']),
    VixMood.shine: (['eee', 'ewe', 'eee', 'eee'], ['ee', 'ee', 'ee', 'ee']),
    VixMood.curious: (['.ee', 'ewe', 'eee', '.ee'], ['..', '.e', 'ee', '.e']),
    VixMood.happy: (['...', '.e.', 'e.e', '...'], ['...', '.e.', 'e.e', '...']),
    VixMood.shy: (['...', '.ee', 'ewe', 'eee'], ['..', '.e', 'ee', 'ee']),
    VixMood.sleep: (['...', '...', 'eee', '...'], ['..', '..', 'ee', '..']),
  };

  /// Colour of every cell for a mood and skirt frame. Cells outside the body are absent.
  static Map<(int, int), Color> cells(VixMood mood, {bool frameB = false}) {
    final grid = [...rows.sublist(0, rows.length - 2), ...(frameB ? skirtB : rows.sublist(rows.length - 2))];
    String at(int x, int y) => (y >= 0 && y < grid.length && x >= 0 && x < grid[y].length) ? grid[y][x] : '.';
    final out = <(int, int), Color>{};
    for (var y = -1; y <= grid.length; y++) {
      for (var x = -1; x <= grid[0].length; x++) {
        final c = at(x, y);
        if (c == '.') {
          if (at(x + 1, y) != '.' || at(x - 1, y) != '.' || at(x, y + 1) != '.' || at(x, y - 1) != '.') out[(x, y)] = outline;
          continue;
        }
        if (c == 'd') {
          out[(x, y)] = fold;
        } else if (at(x, y + 1) == '.' || at(x + 1, y) == '.') {
          out[(x, y)] = shade;
        } else if (at(x, y - 1) == '.' || at(x - 1, y) == '.') {
          out[(x, y)] = light;
        } else if (at(x + 2, y) == '.' || at(x, y + 2) == '.') {
          out[(x, y)] = fold;
        } else {
          out[(x, y)] = body;
        }
      }
    }
    final (left, right) = eyes[mood]!;
    void draw(List<String> p, int x0) {
      for (var dy = 0; dy < p.length; dy++) {
        for (var dx = 0; dx < p[dy].length; dx++) {
          final k = p[dy][dx];
          if (k != '.') out[(x0 + dx, eyeY + dy)] = k == 'w' ? light : eye;
        }
      }
    }

    draw(left, eyeL + 2 - left[0].length);
    draw(right, eyeR);
    return out;
  }
}

/// Paints Vix. [opacity] fades only the body, so eyes can linger when hiding.
class VixSprite extends StatelessWidget {
  const VixSprite({super.key, this.mood = VixMood.idle, this.size = 64, this.opacity = 1, this.frameB = false});

  final VixMood mood;
  final double size;
  final double opacity;
  final bool frameB;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _VixPainter(mood, opacity, frameB)),
    );
  }
}

class _VixPainter extends CustomPainter {
  _VixPainter(this.mood, this.opacity, this.frameB);

  final VixMood mood;
  final double opacity;
  final bool frameB;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 30;
    final paint = Paint()..isAntiAlias = false;
    VixArt.cells(mood, frameB: frameB).forEach((pos, color) {
      final isEye = color == VixArt.eye;
      paint.color = color.withValues(alpha: isEye ? opacity.clamp(0.2, 1.0) : opacity);
      canvas.drawRect(Rect.fromLTWH((pos.$1 + 3) * u, (pos.$2 + 5) * u, u + 0.5, u + 0.5), paint);
    });
  }

  @override
  bool shouldRepaint(_VixPainter old) => old.mood != mood || old.opacity != opacity || old.frameB != frameB;
}
