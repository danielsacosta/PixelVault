import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'carrier_view.dart';
import 'motion.dart';
import 'strokes.dart';

/// Sealing and revealing a video, drawn over its first frame
/// (spec/05-design-system.md § Movimiento, spec/03-engine.md § Portador video).
///
/// The clip runs as a film strip through a gate. One frame of every three is
/// a carrier: as it crosses the gate, its 8×8 blocks are written one by one
/// and it becomes a key frame (marked ■). Once the message is in, the rest of
/// the strip passes predicted (marked □), as the engine encodes it. Revealing
/// reads the carriers in the gate, lifts them into a stack, repairs it and
/// dissolves the stack from the centre as the text comes out.
///
/// A pure function of the hold [p], the clock [t], [working] and [finish],
/// like [CarrierPainter].
class FilmPainter extends CustomPainter {
  FilmPainter({required this.mode, required this.p, required this.t, this.working = 0, this.finish = 0});

  final CarrierMode mode;
  final double p;
  final double t;
  final double working;
  final double finish;

  /// One frame of every [every] carries bits (the engine's `EVERY`).
  static const every = 3;

  /// Carrier frames the animation writes before the message is complete.
  static const written = 3;

  /// Blocks per side of a frame's 8×8 grid as drawn.
  static const gridCols = 6;
  static const gridRows = 4;

  /// Frame [i] carries bits.
  static bool isCarrier(int i) => i >= 0 && i % every == 0;

  /// Frame [i] holds part of the message: a key frame.
  static bool holdsBits(int i) => isCarrier(i) && i ~/ every < written;

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final g = _Film(size);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    switch (mode) {
      case CarrierMode.seal:
        _seal(canvas, g);
      case CarrierMode.reveal:
        _reveal(canvas, g);
      case CarrierMode.still:
        break;
    }
    _pulse(canvas, g);
    canvas.restore();
  }

  /// How far the strip has run, in frames: frame `i` sits in the gate at `u == i`.
  double _roll(double from, double to, double progress) {
    final clock = working > 0 && PvMotion.ambient ? t * 0.6 * working : 0.0;
    return lerp(from, to, progress) + clock;
  }

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, _Film g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.08)) * (1 - smooth(segment(p, 0.86, 1)));
    final veil = math.max(env, 0.35 * working) * live;
    if (veil <= 0) return;
    Strokes.veil(canvas, g.size, 0.4 * veil);
    final u = _roll(-0.5, every * written - 0.5 + 0.9, segment(p, 0.04, 0.88));
    _strip(canvas, g, u, veil, (i, rect, inGate) {
      if (!holdsBits(i)) return;
      // How far this frame has crossed the gate: its blocks are written in order.
      final crossed = clamp01(u - i + 0.5);
      final count = gridCols * gridRows;
      final head = crossed * count;
      for (var k = 0; k < count; k++) {
        final age = head - _serpentine(k);
        if (age < 0) continue;
        final flash = math.max(0.0, 1 - age / 5);
        Strokes.fill(canvas, g.block(rect, k), PvColors.accent, (0.16 + 0.6 * flash) * veil);
      }
      if (inGate && head < count) {
        final k = _fromSerpentine(head.floor());
        final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
        final block = g.block(rect, k);
        Strokes.fill(canvas, block, PvColors.accentLight, (0.6 + 0.4 * beat) * veil);
        // Bits fly from the message below into the block being written.
        for (var b = 0; b < 4; b++) {
          final f = (head * 0.5 + b / 4) % 1.0;
          final from = Offset(g.size.width * (0.2 + 0.6 * Strokes.hash(k * 4 + b)), g.size.height + 8);
          Strokes.bit(canvas, Offset.lerp(from, block.center, easeInOut(f))!, 5, b.isEven ? PvColors.ink : PvColors.accentLight, (1 - f) * veil);
        }
      }
    });
    _gate(canvas, g, veil, flash: smooth(segment(p, 0.84, 0.92)) * (1 - smooth(segment(p, 0.92, 1))));
    if (working > 0) Strokes.scanRow(canvas, g.gate, g.gate.top + (math.sin(t * 2.4) * 0.5 + 0.5) * g.gate.height, 0.8 * working * live);
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, _Film g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.06)) * (1 - smooth(segment(p, 0.72, 0.96)));
    final veil = env * live;
    if (veil <= 0) {
      if (working > 0) _gate(canvas, g, working * live * 0.6);
      return;
    }
    Strokes.veil(canvas, g.size, 0.5 * veil);
    // 1 · Read: the strip runs through the gate; each carrier is scanned.
    final read = segment(p, 0, 0.24);
    final stripAlpha = veil * (1 - smooth(segment(p, 0.22, 0.32)));
    final u = _roll(-0.5, every * written - 0.5 + 0.5, read);
    if (stripAlpha > 0) {
      _strip(canvas, g, u, stripAlpha, (i, rect, inGate) {
        if (!holdsBits(i)) return;
        final crossed = clamp01(u - i + 0.5);
        if (crossed <= 0) return;
        Strokes.fill(canvas, rect.deflate(2), PvColors.accent, (0.12 + 0.3 * (inGate ? 1 : 0)) * stripAlpha);
        if (inGate && crossed < 1) Strokes.scanRow(canvas, rect, rect.top + crossed * rect.height, stripAlpha);
      });
      _gate(canvas, g, stripAlpha);
    }
    // 2 · Stack: the carriers lift out of the strip and pile up in the middle.
    final stack = segment(p, 0.20, 0.48);
    final decrypt = segment(p, 0.68, 0.94);
    final stackAlpha = veil * smooth(segment(p, 0.2, 0.28));
    if (stackAlpha > 0) {
      for (var n = 0; n < written; n++) {
        final f = smooth(segment(stack, n / written * 0.7, n / written * 0.7 + 0.3));
        if (f <= 0) continue;
        final rect = _stacked(g, n).shift(Offset(0, (1 - f) * g.size.height * 0.4));
        canvas.drawRect(rect, Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.55 * f * stackAlpha)));
        Strokes.frame(canvas, rect, n == written - 1 ? PvColors.accentLight : PvColors.accentDim, f * stackAlpha);
        // Each frame drops its bits to the text as it lands.
        if (f < 1) {
          for (var b = 0; b < 3; b++) {
            final drop = (f + b / 3) % 1.0;
            final from = Offset(rect.left + rect.width * (0.2 + 0.3 * b), rect.bottom);
            Strokes.bit(canvas, Offset.lerp(from, Offset(from.dx, g.size.height + 8), drop)!, 5, PvColors.ink, (1 - drop) * stackAlpha);
          }
        }
      }
      // 3 · Repair: blocks of the top frame blink sand, then light up repaired.
      final top = _stacked(g, written - 1);
      final repairEnv = smooth(segment(p, 0.44, 0.52)) * (1 - smooth(segment(p, 0.68, 0.76)));
      final repair = segment(p, 0.46, 0.70);
      final clock = PvMotion.ambient ? t * 0.45 : 0.0;
      for (var k = 0; k < gridCols * gridRows; k++) {
        final block = g.block(top, k);
        if (repairEnv > 0 && Strokes.hash(k + 11) < 0.22) {
          final phase = (repair * 1.6 + clock + Strokes.hash(k + 2)) % 1.0;
          if (phase < 0.8) {
            final damaged = phase < 0.4;
            final a = math.sin((damaged ? phase : phase - 0.4) / 0.4 * math.pi) * repairEnv * stackAlpha;
            Strokes.fill(canvas, block, damaged ? PvColors.sand : PvColors.accentLight, 0.75 * a);
            if (!damaged) Strokes.frame(canvas, block.inflate(1), PvColors.ink, a);
          }
        }
        // 4 · Decrypt: the stack dissolves from its centre out.
        if (decrypt > 0) {
          final d = (block.center - top.center).distance / (top.shortestSide * 0.9);
          final f = segment(decrypt, d * 0.7, d * 0.7 + 0.3);
          if (f > 0 && f < 1) Strokes.fill(canvas, block, PvColors.accentLight, 0.7 * math.sin(f * math.pi) * live);
        }
      }
    }
    if (working > 0) _gate(canvas, g, working * live * 0.6);
  }

  // ── Shared strokes ────────────────────────────────────────────────────

  /// The film: sprocket bands top and bottom and the frames between them,
  /// rolled by [u]. [decorate] draws on each visible frame.
  void _strip(Canvas canvas, _Film g, double u, double a, void Function(int i, Rect rect, bool inGate) decorate) {
    final band = Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.85 * a));
    canvas.drawRect(Rect.fromLTWH(0, 0, g.size.width, g.band), band);
    canvas.drawRect(Rect.fromLTWH(0, g.size.height - g.band, g.size.width, g.band), band);
    // Sprocket holes run with the film.
    final hole = g.band * 0.42;
    final pitch = g.frameW / 4;
    final shift = (u * g.frameW) % pitch;
    for (var x = -shift; x < g.size.width + pitch; x += pitch) {
      for (final y in [(g.band - hole) / 2, g.size.height - (g.band + hole) / 2]) {
        Strokes.fill(canvas, Rect.fromLTWH(x + (pitch - hole) / 2, y, hole + 2, hole + 2), PvColors.surface3, a);
      }
    }
    final first = (u - 2).floor();
    for (var i = first; i <= first + 5; i++) {
      final rect = g.frameAt(i, u);
      if (rect.right < 0 || rect.left > g.size.width) continue;
      final inGate = (rect.center.dx - g.gate.center.dx).abs() < g.frameW / 2;
      // Frames that only look the same (predicted) stay dim; carriers glow faintly.
      Strokes.fill(canvas, rect, isCarrier(i) ? PvColors.accentDim : PvColors.bg, (isCarrier(i) ? 0.18 : 0.22) * a);
      decorate(i, rect, inGate);
      // Gaps between frames, and each frame's mark: ■ key frame, □ predicted.
      canvas.drawRect(Rect.fromLTWH(rect.left - 2, rect.top, 4, rect.height), band);
      final mark = Rect.fromLTWH(rect.left + 6, rect.top + 6, 8, 8);
      if (i >= 0 && holdsBits(i)) {
        Strokes.fill(canvas, mark.inflate(1), PvColors.accentLight, a);
      } else if (i >= 0) {
        Strokes.frame(canvas, mark, PvColors.inkMuted, 0.7 * a, width: 1);
      }
    }
  }

  /// The gate: corner brackets around the frame being written or read.
  void _gate(Canvas canvas, _Film g, double a, {double flash = 0}) {
    if (a <= 0) return;
    final r = g.gate.inflate(3);
    final arm = math.min(r.width, r.height) * 0.18;
    final paint = Paint()..color = PvColors.ink.withValues(alpha: clamp01(a));
    for (final (corner, dx, dy) in [(r.topLeft, 1.0, 1.0), (r.topRight, -1.0, 1.0), (r.bottomLeft, 1.0, -1.0), (r.bottomRight, -1.0, -1.0)]) {
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(arm * dx, 3 * dy)), paint);
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(3 * dx, arm * dy)), paint);
    }
    if (flash > 0) Strokes.fill(canvas, g.gate, PvColors.accentLight, 0.5 * flash * a);
  }

  /// Where the [n]-th frame of the reveal stack lies (later ones on top).
  Rect _stacked(_Film g, int n) {
    final base = Rect.fromCenter(center: g.size.center(Offset.zero), width: g.frameW * 0.92, height: g.gate.height * 0.82);
    final step = math.min(10.0, g.size.shortestSide * 0.04);
    return base.shift(Offset((n - (written - 1) / 2) * step, -(n - (written - 1) / 2) * step));
  }

  /// One expanding frame of light as the overlay leaves.
  void _pulse(Canvas canvas, _Film g) {
    if (finish <= 0 || finish >= 1) return;
    final r = Rect.lerp(g.gate, (Offset.zero & g.size).inflate(8), smooth(finish))!;
    Strokes.frame(canvas, r, PvColors.accentLight, 0.8 * (1 - finish), width: 3);
  }

  int _serpentine(int k) {
    final r = k ~/ gridCols, c = k % gridCols;
    return r * gridCols + (r.isOdd ? gridCols - 1 - c : c);
  }

  int _fromSerpentine(int i) => _serpentine(i);

  @override
  bool shouldRepaint(FilmPainter old) => old.p != p || old.t != t || old.mode != mode || old.working != working || old.finish != finish;
}

class _Film {
  _Film(this.size) : band = math.max(14.0, size.height * 0.12), frameW = size.width / 2.6;

  final Size size;

  /// Height of each sprocket band.
  final double band;

  /// Width of one frame of the strip.
  final double frameW;

  double get frameTop => band + 4;
  double get frameH => size.height - 2 * band - 8;

  /// The gate, centred on the strip.
  Rect get gate => Rect.fromLTWH((size.width - frameW) / 2 + 4, frameTop, frameW - 8, frameH);

  /// Frame [i] when the strip has rolled to [u].
  Rect frameAt(int i, double u) => Rect.fromLTWH(size.width / 2 + (i - u - 0.5) * frameW + 4, frameTop, frameW - 8, frameH);

  /// Block [k] of the 8×8 grid drawn on a frame.
  Rect block(Rect frame, int k) {
    final w = frame.width / FilmPainter.gridCols, h = frame.height / FilmPainter.gridRows;
    return Rect.fromLTWH(frame.left + (k % FilmPainter.gridCols) * w, frame.top + (k ~/ FilmPainter.gridCols) * h, w, h);
  }
}
