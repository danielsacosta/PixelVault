import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'carrier_view.dart';
import 'motion.dart';
import 'strokes.dart';

/// Sealing and revealing a sound, drawn over its spectrogram
/// (spec/05-design-system.md § Movimiento, spec/03-engine.md § Portador audio).
///
/// What moves is what the engine does: a playhead runs through time, the
/// message is written into three voice bands (where voice notes keep the
/// signal), each bit nudges a band's loudness up or down onto its lattice, and
/// every fourth block is a pilot left untouched as the reference the bits are
/// read against. Revealing listens, separates the bits from the pilots,
/// repairs and collapses the bands into one line as the text comes out.
///
/// A pure function of the hold [p], the clock [t], [working] and [finish],
/// like [CarrierPainter].
class SoundPainter extends CustomPainter {
  SoundPainter({required this.mode, required this.p, required this.t, this.working = 0, this.finish = 0, this.levels, this.columns = 0, this.rows = 0});

  final CarrierMode mode;
  final double p;
  final double t;
  final double working;
  final double finish;

  /// The spectrogram under the overlay ([columns] × [rows], low band first),
  /// so the cells that light up are the clip's own. Optional.
  final Uint8List? levels;
  final int columns;
  final int rows;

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

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final g = _SoundGrid(size, columns > 0 ? columns : defaultColumns, rows > 0 ? rows : defaultRows);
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

  double _level(int c, int r) {
    final l = levels;
    if (l == null || columns == 0 || rows == 0 || l.length < columns * rows || c >= columns || r >= rows) return 0.5;
    return l[c * rows + r] / 255;
  }

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, _SoundGrid g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.08)) * (1 - smooth(segment(p, 0.86, 1)));
    final veil = math.max(env, 0.35 * working) * live;
    if (veil <= 0) return;
    Strokes.veil(canvas, g.size, 0.5 * veil);
    _focus(canvas, g, veil);
    _lanes(canvas, g, veil);
    // The playhead runs through time; behind it, every block is written.
    final head = segment(p, 0.06, 0.86) * g.columns;
    for (var c = 0; c < g.columns; c++) {
      final age = head - c;
      if (age < 0) continue;
      if (isPilot(c)) {
        _pilot(canvas, g, c, veil);
        continue;
      }
      final flash = math.max(0.0, 1 - age / 6);
      final settle = easeInOut(clamp01(age / 2.5));
      for (final r in g.laneRows) {
        // A bit moves the band's loudness onto its lattice: up for 1, down for 0.
        final dy = (bitUp(c, r) ? -1 : 1) * g.cellH * 0.22 * settle;
        final shimmer = PvMotion.ambient ? 0.05 * math.sin(t * 3 + c * 0.6 + r) : 0.0;
        final rect = g.cell(c, r).shift(Offset(0, dy));
        Strokes.fill(canvas, rect, PvColors.accent, (0.16 + shimmer + 0.25 * _level(c, r) + 0.55 * flash) * veil);
      }
    }
    // Bits fly from the message below into the blocks the playhead writes.
    for (var c = 0; c < g.columns; c++) {
      final age = head - c;
      if (isPilot(c) || age < 0 || age > 4) continue;
      for (final r in g.laneRows) {
        final f = easeInOut(clamp01(age / 4));
        final from = Offset(g.size.width * (0.15 + 0.7 * Strokes.hash(c * 5 + r)), g.size.height + g.cellH);
        final to = g.cell(c, r).center;
        // An arc, not a straight line: bits rise like a note does.
        final lift = math.sin(f * math.pi) * g.cellH * 2;
        final at = Offset.lerp(from, to, f)! - Offset(0, lift);
        Strokes.bit(canvas, at, math.max(3, g.cellW * 0.35), bitUp(c, r) ? PvColors.ink : PvColors.accentLight, (1 - f * 0.6) * veil);
      }
    }
    if (head > 0 && head < g.columns) {
      final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
      final c = head.floor();
      for (final r in g.laneRows) {
        Strokes.fill(canvas, g.cell(c, r), PvColors.accentLight, (0.55 + 0.35 * beat) * veil);
      }
      Strokes.scanColumn(canvas, Offset.zero & g.size, head * g.cellW, veil);
    }
    // Closing: a wave rolls through the bands as the seal locks in.
    final sweep = smooth(segment(p, 0.84, 1));
    if (sweep > 0 && sweep < 1) _wave(canvas, g, sweep * 1.3 - 0.15, live);
    if (working > 0) {
      final x = (math.sin(t * 1.6) * 0.5 + 0.5) * g.size.width;
      Strokes.scanColumn(canvas, Offset.zero & g.size, x, 0.8 * working * live);
      _breathe(canvas, g, working * live);
    }
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, _SoundGrid g) {
    final live = 1 - finish;
    final env = smooth(segment(p, 0, 0.06)) * (1 - smooth(segment(p, 0.72, 0.96)));
    final veil = env * live;
    if (veil <= 0) {
      if (working > 0) _breathe(canvas, g, working * live);
      return;
    }
    Strokes.veil(canvas, g.size, 0.5 * veil);
    _focus(canvas, g, veil);
    _lanes(canvas, g, veil);
    // 1 · Listen: the playhead plays the clip; a level meter jumps at it.
    final listen = segment(p, 0, 0.24);
    final x = listen * g.size.width;
    for (var c = 0; c < g.columns; c++) {
      final right = (c + 1) * g.cellW;
      if (c * g.cellW > x) continue;
      final fresh = math.max(0.0, 1 - (x - right) / (g.cellW * 3));
      for (final r in g.laneRows) {
        Strokes.fill(canvas, g.cell(c, r), PvColors.accent, (0.10 + 0.45 * fresh * (listen < 1 ? 1 : 0)) * veil);
      }
    }
    if (listen > 0 && listen < 1) {
      final c = math.min(g.columns - 1, (x / g.cellW).floor());
      final jump = PvMotion.ambient ? 0.15 * math.sin(t * 18) : 0.0;
      final height = (clamp01(_meanLevel(g, c) + jump) * g.rows).ceil();
      for (var r = 0; r < height; r++) {
        Strokes.fill(canvas, g.cell(c, r), r < g.rows * 0.6 ? PvColors.accentLight : PvColors.ink, 0.8 * veil);
      }
      Strokes.scanColumn(canvas, Offset.zero & g.size, x, veil);
    }
    // 2 · Separate: pilots light up as the reference; each written block lets
    // go of its bit, which drops to the text.
    for (var c = 0; c < g.columns; c++) {
      final start = 0.20 + 0.22 * (c / g.columns);
      final f = segment(p, start, start + 0.08);
      if (f <= 0 || f >= 1) continue;
      if (isPilot(c)) {
        _pilot(canvas, g, c, veil * math.sin(f * math.pi) * 2);
        continue;
      }
      for (final r in g.laneRows) {
        final cell = g.cell(c, r);
        Strokes.fill(canvas, cell, PvColors.accentLight, 0.5 * (1 - f) * veil);
        final to = Offset(g.size.width * (0.2 + 0.6 * Strokes.hash(c + r * 3)), g.size.height + g.cellH);
        Strokes.bit(
          canvas,
          Offset.lerp(cell.center, to, easeInOut(f))!,
          math.max(3, g.cellW * 0.35),
          bitUp(c, r) ? PvColors.ink : PvColors.accentLight,
          (1 - f * 0.5) * veil,
        );
      }
    }
    // 3 · Repair: a few damaged blocks blink sand, then light up repaired.
    final repairEnv = smooth(segment(p, 0.44, 0.52)) * (1 - smooth(segment(p, 0.68, 0.76)));
    if (repairEnv > 0) {
      final repair = segment(p, 0.46, 0.70);
      final clock = PvMotion.ambient ? t * 0.45 : 0.0;
      for (var c = 0; c < g.columns; c++) {
        if (isPilot(c)) continue;
        for (final r in g.laneRows) {
          if (Strokes.hash(c * 13 + r + 11) > 0.14) continue;
          final phase = (repair * 1.6 + clock + Strokes.hash(c + r * 2)) % 1.0;
          if (phase >= 0.8) continue;
          final damaged = phase < 0.4;
          final a = math.sin((damaged ? phase : phase - 0.4) / 0.4 * math.pi) * repairEnv * veil;
          final cell = g.cell(c, r);
          Strokes.fill(canvas, cell, damaged ? PvColors.sand : PvColors.accentLight, 0.75 * a);
          if (!damaged) Strokes.frame(canvas, cell.inflate(1), PvColors.ink, a);
        }
      }
    }
    // 4 · Decrypt: from the middle out, the three bands fold into one line.
    final decrypt = segment(p, 0.68, 0.94);
    if (decrypt > 0) {
      final mid = g.cell(0, (lanes.first.$1 + lanes.last.$2) ~/ 2).center.dy;
      for (var c = 0; c < g.columns; c++) {
        final d = (c + 0.5 - g.columns / 2).abs() / (g.columns / 2);
        final f = segment(decrypt, d * 0.7, d * 0.7 + 0.3);
        if (f <= 0 || f >= 1) continue;
        for (final r in g.laneRows) {
          final cell = g.cell(c, r);
          final y = lerp(cell.center.dy, mid, easeInOut(f));
          Strokes.fill(
            canvas,
            Rect.fromCenter(center: Offset(cell.center.dx, y), width: cell.width, height: cell.height),
            PvColors.accentLight,
            0.6 * math.sin(f * math.pi) * live,
          );
        }
      }
    }
    if (working > 0) _breathe(canvas, g, working * live);
  }

  // ── Shared strokes ────────────────────────────────────────────────────

  /// Mean loudness of column [c] (0–1), for the level meter.
  double _meanLevel(_SoundGrid g, int c) {
    var sum = 0.0;
    for (var r = 0; r < g.rows; r++) {
      sum += _level(c, r);
    }
    return sum / g.rows;
  }

  /// Darkens what lies outside the voice bands, so the bands that carry the
  /// message stand out of the spectrogram.
  void _focus(Canvas canvas, _SoundGrid g, double a) {
    final shade = Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.45 * a));
    final top = g.rowTop(lanes.last.$2), bottom = g.rowTop(lanes.first.$1) + g.cellH;
    canvas.drawRect(Rect.fromLTRB(0, 0, g.size.width, top), shade);
    canvas.drawRect(Rect.fromLTRB(0, bottom, g.size.width, g.size.height), shade);
  }

  /// The three bands framed, with the faint lattice their loudness snaps to.
  void _lanes(Canvas canvas, _SoundGrid g, double a) {
    final dots = Paint()..color = PvColors.ink.withValues(alpha: clamp01(0.45 * a));
    for (final (lo, hi) in lanes) {
      final rect = Rect.fromLTRB(0, g.rowTop(hi), g.size.width, g.rowTop(lo) + g.cellH);
      Strokes.frame(canvas, rect.deflate(1), PvColors.accentLight, 0.75 * a);
      for (var k = 1; k < 3; k++) {
        final y = rect.top + rect.height * k / 3;
        for (var x = 2.0; x < g.size.width; x += 6) {
          canvas.drawRect(Rect.fromLTWH(x, y, 2, 1), dots);
        }
      }
    }
  }

  /// A pilot block: outlined in sand, never filled (it stays as it was).
  void _pilot(Canvas canvas, _SoundGrid g, int c, double a) {
    for (final (lo, hi) in lanes) {
      final rect = Rect.fromLTRB(c * g.cellW, g.rowTop(hi), (c + 1) * g.cellW, g.rowTop(lo) + g.cellH);
      Strokes.fill(canvas, rect, PvColors.bg, 0.35 * a);
      Strokes.dashed(canvas, rect.deflate(2), PvColors.sand, 0.9 * a);
    }
  }

  /// A sine wave rolling left to right through the written bands.
  void _wave(Canvas canvas, _SoundGrid g, double pos, double a) {
    for (var c = 0; c < g.columns; c++) {
      if (isPilot(c)) continue;
      final d = ((c + 0.5) / g.columns - pos).abs() / 0.12;
      if (d >= 1) continue;
      for (final r in g.laneRows) {
        final rect = g.cell(c, r).shift(Offset(0, -math.cos(d * math.pi / 2) * g.cellH * 0.5));
        Strokes.fill(canvas, rect, PvColors.accentLight, 0.6 * (1 - d) * a);
      }
    }
  }

  /// While the engine works: the bands breathe softly.
  void _breathe(Canvas canvas, _SoundGrid g, double a) {
    final b = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 2.2) : 0.5;
    _lanes(canvas, g, (0.3 + 0.4 * b) * a);
  }

  /// One expanding pair of columns of light as the overlay leaves.
  void _pulse(Canvas canvas, _SoundGrid g) {
    if (finish <= 0 || finish >= 1) return;
    for (var c = 0; c < g.columns; c++) {
      final d = (c + 0.5 - g.columns / 2).abs() / (g.columns / 2);
      final ring = 1 - ((d - finish * 1.2).abs() / 0.18);
      if (ring <= 0) continue;
      for (final r in g.laneRows) {
        Strokes.fill(canvas, g.cell(c, r), PvColors.accentLight, 0.55 * ring * (1 - finish));
      }
    }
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
      old.rows != rows;
}

class _SoundGrid {
  _SoundGrid(this.size, this.columns, this.rows) : cellW = size.width / columns, cellH = size.height / rows;

  final Size size;
  final int columns;
  final int rows;
  final double cellW;
  final double cellH;

  /// Rows inside the three voice bands.
  late final List<int> laneRows = [
    for (final (lo, hi) in SoundPainter.lanes)
      for (var r = lo; r <= hi; r++)
        if (r < rows) r,
  ];

  /// Top edge of spectrogram row [r] (row 0 is at the bottom).
  double rowTop(int r) => size.height - (r + 1) * cellH;

  Rect cell(int c, int r) => Rect.fromLTWH(c * cellW, rowTop(r), cellW, cellH);
}
