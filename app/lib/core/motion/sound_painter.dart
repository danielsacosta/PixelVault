import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../engine/engine_gateway.dart';
import '../design/tokens.dart';
import '../design/widgets/spectrogram.dart';
import 'carrier_view.dart';
import 'motion.dart';
import 'scene.dart';
import 'strokes.dart';

/// Where everything of a sound seal or reveal is at one moment: the window
/// of time in view, the bands on the frequency axis and the cells.
class SoundLayout {
  SoundLayout._(this.size, this.map, this.bits, this.window, this.durationMs, this.write, this.lift, this.head);

  factory SoundLayout.of(Size size, CarrierScene scene, CarrierMode mode, double p, double finish) {
    final exact = scene.exact && scene.map is CellMap;
    final map = exact ? scene.map! as CellMap : DemoPlans.cells(36 * 6);
    final bits = exact ? scene.written! : const <int>[];
    final n = math.min(bits.length, map.length);
    final seal = mode == CarrierMode.seal;
    final write = seal ? BitTimeline.sealClock(n) : BitTimeline.readClock(n);
    final head = mode == CarrierMode.still ? 0.0 : write.head(p);
    final chunkMs = map.chunkBlocks * map.blockMs;
    final regionMs = (map.blocks + 1) * map.blockMs * 1.04;
    final clip = scene.clip?.durationMs ?? 0;
    final duration = clip > 0 ? clip.toDouble() : math.max(regionMs * 2, 8000.0);
    // Close on the first two chunks, then wide enough for the chunk being written.
    final start = math.min(regionMs, 2.0 * chunkMs);
    final perChunk = (map.chunkBlocks - map.chunkBlocks ~/ math.max(1, map.pilotEvery)) * map.bands.length;
    final need = (head / math.max(1, perChunk) + 1) * chunkMs * 1.1;
    final follow = need.clamp(start, math.max(start, regionMs)).toDouble();
    double geo(double a, double b, double t) => math.exp(lerp(math.log(a), math.log(b), clamp01(t)));
    final double window;
    if (mode == CarrierMode.still || size.isEmpty) {
      window = duration;
    } else if (seal) {
      final writing = geo(follow, regionMs, smooth(segment(p, 0.86, 0.96)));
      window = geo(geo(duration, writing, smooth(segment(p, 0, 0.08))), duration, smooth(finish));
    } else {
      final reading = geo(follow, regionMs, smooth(segment(p, 0.22, 0.3)));
      window = geo(geo(duration, reading, smooth(segment(p, 0, 0.04))), duration, math.max(smooth(segment(p, 0.68, 0.82)), smooth(finish)));
    }
    return SoundLayout._(size, map, bits.sublist(0, n), window, duration, write, mode == CarrierMode.reveal ? BitTimeline.liftClock(n) : null, head);
  }

  final Size size;
  final CellMap map;
  final List<int> bits;

  /// Milliseconds of the clip in view, from its start.
  final double window;
  final double durationMs;
  final BitClock write;
  final BitClock? lift;

  /// Cells written or read so far.
  final double head;

  int get count => bits.length;

  /// Edges of the 16 rows of the clip's spectrogram, in Hz (pv_core's preview).
  static const edges = [60, 120, 200, 300, 450, 650, 900, 1200, 1600, 2100, 2700, 3400, 4200, 5200, 6400, 7800, 9600];

  /// Height of the waveform strip on top.
  double get waveHeight => math.min(44, size.height * 0.24);
  Rect get wave => Rect.fromLTWH(0, 0, size.width, waveHeight);
  Rect get spectrum => Rect.fromLTRB(0, waveHeight + 4, size.width, size.height);

  double x(double ms) => ms / window * size.width;

  /// Screen height of a frequency on the spectrogram's axis.
  double y(double hz) {
    final s = spectrum;
    final rowH = s.height / 16;
    final f = hz.clamp(edges.first.toDouble(), edges.last.toDouble());
    var r = 0;
    while (r < 15 && f >= edges[r + 1]) {
      r++;
    }
    final frac = math.log(f / edges[r]) / math.log(edges[r + 1] / edges[r]);
    return s.bottom - (r + frac) * rowH;
  }

  /// Cell [i]: its time block and band, nudged up for a 1 and down for a 0
  /// once written (the bit moves the band's level onto its lattice).
  Rect cell(int i, {bool nudge = false}) {
    final b = map.block(i), band = map.bands[map.band(i)];
    final r = Rect.fromLTRB(x(b * map.blockMs.toDouble()), y(band.$2.toDouble()), x((b + 1) * map.blockMs.toDouble()), y(band.$1.toDouble()));
    if (!nudge) return r;
    final d = math.min(3.0, r.height * 0.18);
    return r.shift(Offset(0, bits[i] == 1 ? -d : d));
  }

  /// The span of the carrier bands on the frequency axis.
  (double, double) get lanes => (y(map.bands.last.$2.toDouble()), y(map.bands.first.$1.toDouble()));

  Offset? bitCenter(int i) => i < 0 || i >= count ? null : cell(i, nudge: true).center;
}

/// Sealing and revealing a sound (spec/05-design-system.md § Movimiento,
/// spec/03-engine.md § Portador audio).
///
/// Over the clip's real waveform and spectrogram, the window dives into the
/// first seconds, where the engine writes. The carrier bands sit at their
/// real frequencies; every fourth block is a pilot left untouched; inside
/// each chunk of 16 blocks the bits land band by band in scattered blocks,
/// exactly as the engine interleaves them, each one nudging its cell up (1)
/// or down (0). The window widens chunk by chunk as the bits speed up.
/// Revealing listens to the same cells, lets the bits go, repairs and folds
/// the bands into one line.
///
/// A pure function of the hold [p], the clock [t], [working] and [finish].
class SoundPainter extends CustomPainter {
  SoundPainter({
    required this.mode,
    required this.p,
    required this.t,
    this.working = 0,
    this.finish = 0,
    this.levels,
    this.columns = 0,
    this.rows = 0,
    this.scene = const CarrierScene(),
  });

  final CarrierMode mode;
  final double p;
  final double t;
  final double working;
  final double finish;

  /// The whole clip's spectrogram ([columns] × [rows], low band first), used
  /// when the scene has no block detail. Optional.
  final Uint8List? levels;
  final int columns;
  final int rows;
  final CarrierScene scene;

  /// Columns drawn when the clip gives none.
  static const defaultColumns = 32;

  /// Rows of the spectrogram (bands from 60 Hz to 9.6 kHz, low first).
  static const defaultRows = 16;

  /// The three voice bands that carry bits, as spectrogram rows (low, high):
  /// 300–900 Hz, 900–1 600 Hz and 1 600–2 700 Hz.
  static const lanes = [(3, 5), (6, 7), (8, 9)];

  /// Every fourth block is a pilot: never written, it is what bits are read against.
  static bool isPilot(int column) => column % 4 == 0;

  /// Whether the bit written in a cell nudges it up (true) or down.
  static bool bitUp(int column, int row) => Strokes.hash(column * 31 + row * 7) > 0.5;

  SoundLayout layout(Size size) => SoundLayout.of(size, scene, mode, p, finish);

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final g = layout(size);
    final live = 1 - finish;
    final env = mode == CarrierMode.seal ? smooth(segment(p, 0, 0.06)) : smooth(segment(p, 0, 0.04)) * (1 - smooth(segment(p, 0.78, 0.94)));
    final a = math.max(env, 0.35 * working) * live;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.surface1);
    _spectrum(canvas, g);
    _wave(canvas, g, a);
    if (a > 0) {
      _ruler(canvas, g, a);
      // Bands and pilots only once the engine says which layout it uses.
      if (g.count > 0) {
        _focus(canvas, g, a);
        _pilots(canvas, g, a);
        _bands(canvas, g, a);
      }
      if (mode == CarrierMode.seal) {
        _seal(canvas, g, a);
      } else {
        _reveal(canvas, g, a);
      }
      if (working > 0) _breathe(canvas, g, working * live);
    }
    _pulse(canvas, g);
    canvas.restore();
  }

  // ── The clip ──────────────────────────────────────────────────────────

  /// The clip's own spectrogram over the window in view: its 40 ms blocks
  /// when close, grouped when wide.
  void _spectrum(Canvas canvas, SoundLayout g) {
    final s = g.spectrum;
    final rowH = s.height / 16;
    final detail = scene.clip?.detail ?? const <int>[];
    final blocks = detail.length ~/ AudioClip.detailBands;
    final paint = Paint();
    final step = math.max(5.0, g.x(AudioClip.detailMs.toDouble()));
    for (var x0 = 0.0; x0 < s.width; x0 += step) {
      final t0 = x0 / s.width * g.window, t1 = (x0 + step) / s.width * g.window;
      for (var r = 0; r < 16; r++) {
        var level = 0;
        if (blocks > 0) {
          final b0 = (t0 / AudioClip.detailMs).floor(), b1 = math.max(b0 + 1, (t1 / AudioClip.detailMs).ceil());
          for (var b = b0; b < b1 && b < blocks; b++) {
            level = math.max(level, detail[b * AudioClip.detailBands + r]);
          }
        } else {
          level = _fallback(t0 / g.durationMs, r);
        }
        paint.color = SpectrogramPainter.shade(level);
        canvas.drawRect(Rect.fromLTWH(x0, s.bottom - (r + 1) * rowH, step - 1, rowH - 1), paint);
      }
    }
  }

  /// The whole-clip spectrogram the screen already has, when there is no detail.
  int _fallback(double at, int r) {
    final l = levels;
    if (l != null && columns > 0 && rows > 0 && l.length >= columns * rows) {
      final c = (at * columns).floor().clamp(0, columns - 1);
      return l[c * rows + (r * rows ~/ 16).clamp(0, rows - 1)];
    }
    return (Strokes.hash((at * 64).floor() * 16 + r) * 200).round();
  }

  /// The real waveform; where bits are already in, it turns accent: the
  /// signal there carries the message.
  void _wave(Canvas canvas, SoundLayout g, double a) {
    final w = g.wave;
    final wave = scene.clip?.wave ?? const <int>[];
    final pairs = wave.length ~/ 2;
    final mid = w.center.dy, half = w.height / 2 - 2;
    final written = mode == CarrierMode.seal ? _writtenMs(g) : 0.0;
    final step = 2.0;
    for (var x0 = 0.0; x0 < w.width; x0 += step) {
      final t0 = x0 / w.width * g.window, t1 = (x0 + step) / w.width * g.window;
      var lo = 128, hi = 128;
      if (pairs > 0) {
        final p0 = (t0 / AudioClip.waveMs).floor(), p1 = math.max(p0 + 1, (t1 / AudioClip.waveMs).ceil());
        for (var k = p0; k < p1 && k < pairs; k++) {
          lo = math.min(lo, wave[2 * k]);
          hi = math.max(hi, wave[2 * k + 1]);
        }
      } else {
        final v = _fallback(t0 / g.durationMs, 6) ~/ 2;
        (lo, hi) = (128 - v ~/ 2, 128 + v ~/ 2);
      }
      final top = mid - (hi - 128) / 127 * half, bottom = mid - (lo - 128) / 127 * half;
      final on = t0 < written;
      final c = on ? Color.lerp(PvColors.inkMuted, PvColors.accentLight, a)! : PvColors.inkMuted;
      canvas.drawRect(Rect.fromLTRB(x0, top, x0 + step - 0.5, math.max(bottom, top + 1)), Paint()..color = c.withValues(alpha: 0.85));
    }
    canvas.drawRect(Rect.fromLTWH(0, mid - 0.5, w.width, 1), Paint()..color = PvColors.surface3);
  }

  /// End of the last block a bit has been written into.
  double _writtenMs(SoundLayout g) {
    final h = g.head.floor();
    if (h <= 0) return 0;
    var top = 0;
    for (var i = 0; i < math.min(h, g.count); i++) {
      top = math.max(top, g.map.block(i));
    }
    return (top + 1) * g.map.blockMs.toDouble();
  }

  /// Darkens what lies outside the carrier bands, and a little inside, so
  /// the cells read over the sound.
  void _focus(Canvas canvas, SoundLayout g, double a) {
    final s = g.spectrum;
    final (top, bottom) = g.lanes;
    final shade = Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.6 * a));
    canvas.drawRect(Rect.fromLTRB(0, s.top, s.width, top), shade);
    canvas.drawRect(Rect.fromLTRB(0, bottom, s.width, s.bottom), shade);
    canvas.drawRect(Rect.fromLTRB(0, top, s.width, bottom), Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.3 * a)));
  }

  /// Seconds along the bottom of the waveform.
  void _ruler(Canvas canvas, SoundLayout g, double a) {
    final secs = g.window / 1000;
    final every = secs <= 8
        ? 1
        : secs <= 40
        ? 5
        : secs <= 120
        ? 10
        : 30;
    final paint = Paint()..color = PvColors.inkMuted.withValues(alpha: clamp01(0.7 * a));
    for (var s = every; s < secs; s += every) {
      final x = g.x(s * 1000.0);
      canvas.drawRect(Rect.fromLTWH(x, g.wave.bottom - 5, 1, 5), paint);
    }
  }

  /// The pilot blocks of the carrier region: outlined in sand, left as they were.
  void _pilots(Canvas canvas, SoundLayout g, double a) {
    final (top, bottom) = g.lanes;
    final every = math.max(1, g.map.pilotEvery);
    for (var b = 0; b <= g.map.blocks; b += every) {
      final r = Rect.fromLTRB(g.x(b * g.map.blockMs.toDouble()), top, g.x((b + 1) * g.map.blockMs.toDouble()), bottom);
      if (r.left > g.size.width) break;
      if (r.width >= 5) {
        Strokes.dashed(canvas, r.deflate(1), PvColors.sand, 0.8 * a);
      } else {
        canvas.drawRect(Rect.fromLTWH(r.left, top, math.max(1, r.width), bottom - top), Paint()..color = PvColors.sand.withValues(alpha: clamp01(0.35 * a)));
      }
    }
  }

  /// Each carrier band framed over the region it carries.
  void _bands(Canvas canvas, SoundLayout g, double a) {
    final end = g.x((g.map.blocks + 1) * g.map.blockMs.toDouble());
    for (final (lo, hi) in g.map.bands) {
      final r = Rect.fromLTRB(0, g.y(hi.toDouble()), math.min(end, g.size.width), g.y(lo.toDouble()));
      Strokes.frame(canvas, r, PvColors.accentLight, 0.55 * a, width: 1);
    }
  }

  /// A written (or read) cell: its digit when big, its colour when small.
  void _cell(Canvas canvas, SoundLayout g, int i, double fresh, double a) {
    final r = g.cell(i, nudge: true);
    if (r.right < 0 || r.left > g.size.width) return;
    final bit = g.bits[i];
    if (r.width >= 12 && r.height >= 14) {
      Strokes.fill(canvas, r, BitGlyphs.color(bit), (0.2 + 0.5 * fresh) * a);
      final px = math.min(r.width / 6, r.height / 8).floorToDouble().clamp(1.0, 4.0);
      BitGlyphs.draw(canvas, r.center, bit, px, PvColors.bg, 0.5 * a);
      BitGlyphs.draw(canvas, r.center - const Offset(1, 1), bit, px, BitGlyphs.color(bit), a);
    } else {
      canvas.drawRect(r.deflate(r.width > 3 ? 0.5 : 0), Paint()..color = BitGlyphs.color(bit).withValues(alpha: clamp01((0.55 + 0.4 * fresh) * a)));
    }
  }

  /// The chunk the head is in: a bracket over its blocks.
  void _chunk(Canvas canvas, SoundLayout g, int i, double a) {
    final c = g.map.block(i) ~/ g.map.chunkBlocks;
    final ms = g.map.chunkBlocks * g.map.blockMs.toDouble();
    final left = g.x(c * ms), right = g.x((c + 1) * ms);
    final (top, _) = g.lanes;
    final paint = Paint()..color = PvColors.accentLight.withValues(alpha: clamp01(0.8 * a));
    canvas.drawRect(Rect.fromLTRB(left, top - 6, right, top - 4), paint);
    canvas.drawRect(Rect.fromLTWH(left, top - 6, 2, 6), paint);
    canvas.drawRect(Rect.fromLTWH(right - 2, top - 6, 2, 6), paint);
  }

  void _head(Canvas canvas, SoundLayout g, int i, double a) {
    if (i < 0 || i >= g.count) return;
    final r = g.cell(i);
    final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
    Strokes.fill(canvas, r, PvColors.accentLight, (0.35 + 0.4 * beat) * a);
    Strokes.frame(canvas, r.inflate(2), PvColors.ink, a);
    // The moment in the waveform this cell is.
    canvas.drawRect(Rect.fromLTWH(r.center.dx - 0.5, 0, 1, g.wave.bottom), Paint()..color = PvColors.accentLight.withValues(alpha: clamp01(0.7 * a)));
    _chunk(canvas, g, i, a);
  }

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, SoundLayout g, double a) {
    final head = g.head;
    final glow = 6 + head * 0.05;
    for (var i = 0; i < math.min(g.count, head.ceil()); i++) {
      final landed = segment(p, g.write.at(i) + BitTimeline.span * 0.6, g.write.at(i) + BitTimeline.span);
      _cell(canvas, g, i, 1 - clamp01((head - i) / glow), a * landed);
    }
    if (head < g.count) _head(canvas, g, head.floor(), a);
    final sweep = smooth(segment(p, 0.88, 1));
    if (sweep > 0 && sweep < 1) _roll(canvas, g, sweep, a);
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, SoundLayout g, double a) {
    final head = g.head;
    final lift = g.lift!.head(p);
    final collapse = segment(p, 0.68, 0.84);
    final (top, bottom) = g.lanes;
    final mid = (top + bottom) / 2;
    for (var i = 0; i < math.min(g.count, head.ceil()); i++) {
      final gone = i < lift ? clamp01((p - g.lift!.at(i)) / BitTimeline.span) : 0.0;
      if (collapse > 0) {
        // Decrypt: the bands fold into one line as the text comes out.
        final r = g.cell(i);
        final c = Offset(r.center.dx, lerp(r.center.dy, mid, easeInOut(collapse)));
        Strokes.fill(
          canvas,
          Rect.fromCenter(center: c, width: r.width, height: math.max(2, r.height * (1 - collapse))),
          PvColors.accentLight,
          0.5 * (1 - collapse) * a,
        );
        continue;
      }
      _cell(canvas, g, i, 1 - clamp01((head - i) / (6 + head * 0.05)), a * (1 - 0.7 * gone));
    }
    if (head < g.count && p < 0.24) {
      _head(canvas, g, head.floor(), a);
    }
    final repairEnv = smooth(segment(p, 0.46, 0.52)) * (1 - smooth(segment(p, 0.66, 0.72)));
    if (repairEnv > 0) _roll(canvas, g, segment(p, 0.46, 0.70), repairEnv * a, sand: true);
  }

  /// A band of light rolling through the carrier region at [pos] (0–1).
  void _roll(Canvas canvas, SoundLayout g, double pos, double a, {bool sand = false}) {
    final (top, bottom) = g.lanes;
    final end = math.min(g.size.width, g.x((g.map.blocks + 1) * g.map.blockMs.toDouble()));
    final at = pos * 1.2 * end - 0.1 * end;
    final width = math.max(16.0, end * 0.08);
    final r = Rect.fromLTRB(at - width, top, at, bottom);
    final c = sand ? PvColors.sand : PvColors.accentLight;
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [
            c.withValues(alpha: 0),
            c.withValues(alpha: clamp01(0.6 * a)),
          ],
        ).createShader(r),
    );
  }

  /// While the engine works: a playhead runs the region, the bands breathe.
  void _breathe(Canvas canvas, SoundLayout g, double a) {
    final pos = PvMotion.ambient ? (t * 0.4) % 1.0 : 0.5;
    _roll(canvas, g, pos, 0.7 * a);
  }

  void _pulse(Canvas canvas, SoundLayout g) {
    if (finish <= 0 || finish >= 1) return;
    _roll(canvas, g, smooth(finish), 0.8 * (1 - finish));
  }

  @override
  bool shouldRepaint(SoundPainter old) =>
      old.p != p ||
      old.t != t ||
      old.mode != mode ||
      old.working != working ||
      old.finish != finish ||
      old.levels != levels ||
      old.columns != columns ||
      old.rows != rows ||
      old.scene != scene;
}
