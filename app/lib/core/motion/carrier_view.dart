import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'film_painter.dart';
import 'motion.dart';
import 'sound_painter.dart';

/// What the carrier is doing.
enum CarrierMode {
  /// Just the photo (or the empty frame).
  still,

  /// Hiding: bits fly in and are written block by block.
  seal,

  /// Revealing: scan, extract, repair, decrypt.
  reveal,
}

/// What carries the message. Each one has its own animation, drawn from
/// what the engine really does with it.
enum CarrierKind {
  /// 8×8 blocks of a photo ([CarrierPainter]).
  photo,

  /// Voice bands of a sound, over its spectrogram ([SoundPainter]).
  audio,

  /// Carrier frames of a film strip ([FilmPainter]).
  video,
}

/// A spectrogram to align the sound animation with: [columns] × [rows]
/// levels (0–255), column by column, low band first.
class SpectrumLevels {
  const SpectrumLevels(this.levels, this.columns, this.rows);

  final Uint8List levels;
  final int columns;
  final int rows;
}

/// The carrier with the message moving through it: the blocks of a photo,
/// the bands of a sound or the frames of a video
/// (spec/05-design-system.md § Movimiento).
///
/// Everything is a function of the hold progress [progress] **and** a clock:
/// the clock keeps light moving while the hold pauses or while the engine
/// works, so the animation never freezes or cuts. When [done] turns true the
/// overlay settles out with one last pulse instead of disappearing at once.
class CarrierView extends StatefulWidget {
  const CarrierView({
    super.key,
    required this.photo,
    this.backdrop,
    this.kind = CarrierKind.photo,
    this.spectrum,
    this.mode = CarrierMode.still,
    this.progress = 0,
    this.working = false,
    this.done = false,
  });

  /// Encoded image file (PNG/JPEG). Null shows [backdrop] or the empty frame.
  final Uint8List? photo;

  /// What to show when there is no photo (an audio clip's spectrogram).
  final Widget? backdrop;

  /// Which animation plays over it.
  final CarrierKind kind;

  /// The clip's spectrogram, so the sound animation lights its own cells.
  final SpectrumLevels? spectrum;
  final CarrierMode mode;
  final double progress;

  /// The engine is busy: keep a working loop on screen.
  final bool working;

  /// The operation finished: play the closing pulse and clear the overlay.
  final bool done;

  @override
  State<CarrierView> createState() => _CarrierViewState();
}

class _CarrierViewState extends State<CarrierView> with TickerProviderStateMixin {
  late final Ticker _clock = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6));
  late final AnimationController _finish = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (900 / PvMotion.speed).round()),
  );
  double _t = 0;

  bool get _active => widget.mode != CarrierMode.still && !widget.done;

  @override
  void initState() {
    super.initState();
    _sync();
    if (widget.done) _finish.value = 1;
  }

  @override
  void didUpdateWidget(CarrierView old) {
    super.didUpdateWidget(old);
    _sync();
    if (widget.done && !old.done) _finish.forward(from: 0);
    if (!widget.done && old.done) _finish.value = 0;
  }

  /// The clock only runs while there is something to animate, and never in
  /// test mode (frames must settle there).
  void _sync() {
    final run = PvMotion.ambient && _active;
    if (run && !_clock.isActive) _clock.start();
    if (!run && _clock.isActive) _clock.stop();
  }

  @override
  void dispose() {
    _clock.dispose();
    _finish.dispose();
    super.dispose();
  }

  CustomPainter _painter(double finish) {
    final (mode, p, working) = (widget.mode, widget.progress, widget.working ? 1.0 : 0.0);
    final s = widget.spectrum;
    return switch (widget.kind) {
      CarrierKind.photo => CarrierPainter(mode: mode, p: p, t: _t, working: working, finish: finish),
      CarrierKind.audio => SoundPainter(
        mode: mode,
        p: p,
        t: _t,
        working: working,
        finish: finish,
        levels: s?.levels,
        columns: s?.columns ?? 0,
        rows: s?.rows ?? 0,
      ),
      CarrierKind.video => FilmPainter(mode: mode, p: p, t: _t, working: working, finish: finish),
    };
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    const empty = CustomPaint(painter: _EmptyFrame());
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null) Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => empty) else widget.backdrop ?? empty,
          AnimatedBuilder(
            animation: _finish,
            builder: (_, _) => CustomPaint(painter: _painter(widget.done ? _finish.value : 0)),
          ),
        ],
      ),
    );
  }
}

/// Dim tiles shown before a photo is chosen.
class _EmptyFrame extends CustomPainter {
  const _EmptyFrame();

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 12;
    for (var y = 0.0, r = 0; y < size.height; y += cell, r++) {
      for (var x = 0.0, c = 0; x < size.width; x += cell, c++) {
        final shade = (r + c).isEven ? PvColors.surface2 : PvColors.surface1;
        canvas.drawRect(Rect.fromLTWH(x, y, cell + 0.5, cell + 0.5), Paint()..color = shade);
      }
    }
  }

  @override
  bool shouldRepaint(_EmptyFrame oldDelegate) => false;
}

/// Pure painter for one frame. Public so tests can paint any moment.
class CarrierPainter extends CustomPainter {
  CarrierPainter({required this.mode, required this.p, required this.t, this.working = 0, this.finish = 0});

  final CarrierMode mode;
  final double p;
  final double t;
  final double working;
  final double finish;

  static const cols = 16;

  /// Stable pseudo-random value in [0, 1) for a cell.
  static double hash(int k) {
    final x = math.sin(k * 12.9898 + 78.233) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final cell = size.width / cols;
    final rows = (size.height / cell).ceil();
    final g = _Grid(size, cell, rows);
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

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, _Grid g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.08)) * (1 - smooth(segment(p, 0.86, 1)));
    final veil = math.max(env, 0.35 * working) * live;
    if (veil <= 0) return;
    _veil(canvas, g, 0.5 * veil);
    _lines(canvas, g, veil);
    // The write head runs the blocks in serpentine order.
    final head = segment(p, 0.06, 0.86) * g.count;
    for (var k = 0; k < g.count; k++) {
      final order = g.serpentine(k).toDouble();
      final age = head - order;
      if (age < 0) continue;
      final flash = math.max(0.0, 1 - age / (cols * 1.2));
      final shimmer = PvMotion.ambient ? 0.06 * math.sin(t * 3 + k * 0.7) : 0.0;
      _fill(canvas, g.rect(k), PvColors.accent, (0.14 + shimmer + 0.6 * flash) * veil);
    }
    if (head > 0 && head < g.count) {
      final k = g.fromSerpentine(head.floor());
      final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
      _fill(canvas, g.rect(k), PvColors.accentLight, (0.65 + 0.35 * beat) * veil);
      _frame(canvas, g.rect(k).inflate(2), PvColors.ink, veil);
    }
    // Bits travel from the text below into the blocks being written.
    for (var k = 0; k < g.count; k++) {
      final age = head - g.serpentine(k);
      if (age < 0 || age > cols * 2) continue;
      final f = easeInOut(clamp01(age / (cols * 2)));
      final from = Offset(g.size.width * (0.15 + 0.7 * hash(k)), g.size.height + g.cell);
      final to = g.rect(k).center;
      final wobble = PvMotion.ambient ? math.sin(t * 7 + k) * 3 * (1 - f) : 0.0;
      final at = Offset.lerp(from, to, f)! + Offset(wobble, 0);
      _bit(canvas, at, g.cell * 0.22, hash(k + 7) > 0.5 ? PvColors.ink : PvColors.accentLight, (1 - f * 0.6) * veil);
    }
    // Closing shine: a diagonal band sweeps the photo as the seal locks in.
    final sweep = smooth(segment(p, 0.84, 1));
    if (sweep > 0 && sweep < 1) _band(canvas, g, sweep, live);
    if (working > 0) _scan(canvas, g, (math.sin(t * 2.4) * 0.5 + 0.5) * g.size.height, 0.8 * working * live);
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, _Grid g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.06)) * (1 - smooth(segment(p, 0.72, 0.96)));
    final veil = env * live;
    if (veil <= 0) return;
    _veil(canvas, g, 0.55 * veil);
    _lines(canvas, g, veil * 0.8);
    // 1 · Scan: a bright line reads the blocks top to bottom.
    final scan = segment(p, 0, 0.24);
    final lineY = scan * g.size.height;
    for (var k = 0; k < g.count; k++) {
      final r = g.rect(k);
      if (r.top > lineY) continue;
      final fresh = math.max(0.0, 1 - (lineY - r.bottom) / (g.cell * 3));
      _fill(canvas, r, PvColors.accent, (0.10 + 0.45 * fresh * (scan < 1 ? 1 : 0)) * veil);
    }
    if (scan > 0 && scan < 1) _scan(canvas, g, lineY, veil);
    // 2 · Extract: each block lets go of its bit, which drifts down to the text.
    for (var k = 0; k < g.count; k++) {
      final start = 0.20 + 0.22 * (k / g.count);
      final f = segment(p, start, start + 0.08);
      if (f <= 0 || f >= 1) continue;
      final r = g.rect(k);
      _fill(canvas, r, PvColors.accentLight, 0.5 * (1 - f) * veil);
      final to = Offset(g.size.width * (0.2 + 0.6 * hash(k + 3)), g.size.height + g.cell);
      _bit(canvas, Offset.lerp(r.center, to, easeInOut(f))!, g.cell * 0.22, PvColors.ink, (1 - f * 0.5) * veil);
    }
    // 3 · Repair: damaged blocks blink sand, then light up repaired. The cycle
    // runs on progress and on the clock, so it keeps going while the engine
    // answers, and fades in and out with the phase (no pops at the edges).
    final repairEnv = smooth(segment(p, 0.44, 0.52)) * (1 - smooth(segment(p, 0.68, 0.76)));
    if (repairEnv > 0) {
      final repair = segment(p, 0.46, 0.70);
      final clock = PvMotion.ambient ? t * 0.45 : 0.0;
      for (var k = 0; k < g.count; k++) {
        if (hash(k + 11) > 0.12) continue;
        final phase = (repair * 1.6 + clock + hash(k + 2)) % 1.0;
        if (phase >= 0.8) continue;
        final damaged = phase < 0.4;
        final a = math.sin((damaged ? phase : phase - 0.4) / 0.4 * math.pi) * repairEnv * veil;
        final r = g.rect(k);
        _fill(canvas, r, damaged ? PvColors.sand : PvColors.accentLight, 0.75 * a);
        if (!damaged) _frame(canvas, r.inflate(1), PvColors.ink, a);
      }
    }
    // 4 · Decrypt: the grid dissolves from the centre out, the photo comes back.
    final decrypt = segment(p, 0.68, 0.94);
    if (decrypt > 0) {
      final c = g.size.center(Offset.zero);
      final far = c.distance;
      for (var k = 0; k < g.count; k++) {
        final r = g.rect(k);
        final d = (r.center - c).distance / far;
        final f = segment(decrypt, d * 0.7, d * 0.7 + 0.3);
        if (f <= 0 || f >= 1) continue;
        _fill(canvas, r, PvColors.accentLight, 0.6 * math.sin(f * math.pi) * live);
      }
    }
  }

  // ── Shared strokes ────────────────────────────────────────────────────

  /// One expanding ring of light as the overlay leaves.
  void _pulse(Canvas canvas, _Grid g) {
    if (finish <= 0 || finish >= 1) return;
    final c = g.size.center(Offset.zero);
    final far = c.distance;
    for (var k = 0; k < g.count; k++) {
      final r = g.rect(k);
      final d = (r.center - c).distance / far;
      final ring = 1 - ((d - finish * 1.2).abs() / 0.18);
      if (ring > 0) _fill(canvas, r, PvColors.accentLight, 0.55 * ring * (1 - finish));
    }
  }

  void _veil(Canvas canvas, _Grid g, double a) => canvas.drawRect(Offset.zero & g.size, Paint()..color = PvColors.bg.withValues(alpha: a));

  void _lines(Canvas canvas, _Grid g, double a) {
    final paint = Paint()
      ..color = PvColors.accentDim.withValues(alpha: 0.45 * a)
      ..strokeWidth = 1;
    for (var c = 1; c < cols; c++) {
      canvas.drawLine(Offset(c * g.cell, 0), Offset(c * g.cell, g.size.height), paint);
    }
    for (var r = 1; r < g.rows; r++) {
      canvas.drawLine(Offset(0, r * g.cell), Offset(g.size.width, r * g.cell), paint);
    }
  }

  void _scan(Canvas canvas, _Grid g, double y, double a) {
    final trail = Rect.fromLTRB(0, y - g.cell * 2, g.size.width, y);
    canvas.drawRect(
      trail,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            PvColors.accent.withValues(alpha: 0),
            PvColors.accent.withValues(alpha: 0.45 * a),
          ],
        ).createShader(trail),
    );
    canvas.drawRect(Rect.fromLTWH(0, y - 1.5, g.size.width, 3), Paint()..color = PvColors.accentLight.withValues(alpha: a));
  }

  void _band(Canvas canvas, _Grid g, double s, double a) {
    final span = g.size.width + g.size.height;
    final pos = s * span * 1.3 - span * 0.15;
    for (var k = 0; k < g.count; k++) {
      final r = g.rect(k);
      final d = ((r.center.dx + r.center.dy) - pos).abs() / (g.cell * 2.5);
      if (d < 1) _fill(canvas, r, PvColors.accentLight, 0.55 * (1 - d) * a);
    }
  }

  void _fill(Canvas canvas, Rect r, Color c, double a) {
    if (a <= 0) return;
    canvas.drawRect(r.deflate(1), Paint()..color = c.withValues(alpha: clamp01(a)));
  }

  void _frame(Canvas canvas, Rect r, Color c, double a) {
    if (a <= 0) return;
    canvas.drawRect(
      r,
      Paint()
        ..color = c.withValues(alpha: clamp01(a))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _bit(Canvas canvas, Offset at, double side, Color c, double a) {
    if (a <= 0) return;
    canvas.drawRect(Rect.fromCenter(center: at, width: side, height: side), Paint()..color = c.withValues(alpha: clamp01(a)));
  }

  @override
  bool shouldRepaint(CarrierPainter old) => old.p != p || old.t != t || old.mode != mode || old.working != working || old.finish != finish;
}

class _Grid {
  _Grid(this.size, this.cell, this.rows) : count = CarrierPainter.cols * rows;

  final Size size;
  final double cell;
  final int rows;
  final int count;

  Rect rect(int k) => Rect.fromLTWH((k % CarrierPainter.cols) * cell, (k ~/ CarrierPainter.cols) * cell, cell, cell);

  /// Position of cell [k] in serpentine (boustrophedon) order.
  int serpentine(int k) {
    final r = k ~/ CarrierPainter.cols, c = k % CarrierPainter.cols;
    return r * CarrierPainter.cols + (r.isOdd ? CarrierPainter.cols - 1 - c : c);
  }

  /// Cell at serpentine position [i] (the inverse of [serpentine]).
  int fromSerpentine(int i) => serpentine(i);
}
