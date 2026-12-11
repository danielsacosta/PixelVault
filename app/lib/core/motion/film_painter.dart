import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../engine/engine_gateway.dart';
import '../design/tokens.dart';
import 'carrier_view.dart';
import 'motion.dart';
import 'scene.dart';
import 'strokes.dart';

/// Where everything of a video seal or reveal is at one moment: the film
/// strip of real frames, the camera over it and the blocks.
class FilmLayout {
  FilmLayout._(this.size, this.cam, this.map, this.bits, this.aspect, this.roll, this.write, this.lift, this.head);

  factory FilmLayout.of(Size size, CarrierScene scene, CarrierMode mode, double p, double finish, double t, double working) {
    final exact = scene.exact && scene.map is BlockMap;
    final aspect = scene.width > 0 && scene.height > 0 ? scene.width / scene.height : 16 / 9;
    final map = exact ? scene.map! as BlockMap : DemoPlans.blocks(scene.width > 0 ? scene.width : 320, scene.height > 0 ? scene.height : 180);
    final bits = exact ? scene.written! : const <int>[];
    final n = math.min(bits.length, map.perFrame * map.frames.length);
    final seal = mode == CarrierMode.seal;
    final write = seal ? BitTimeline.sealClock(n) : BitTimeline.readClock(n);
    final head = mode == CarrierMode.still ? 0.0 : write.head(p);
    final g = FilmLayout._(size, Cam.identity, map, bits.sublist(0, n), aspect, 0, write, null, head);
    // The frame the head is in sits in the gate; once the message is in, the
    // strip runs on: the engine encodes the rest of the clip.
    final carrier = map.frames[(head.floor() ~/ math.max(1, map.perFrame)).clamp(0, map.frames.length - 1)].toDouble();
    final after = seal ? smooth(segment(p, 0.9, 1)) * 2 + (PvMotion.ambient ? t * 0.8 * working : 0) : 0.0;
    // Only as far as the frames the strip has (the engine sends the first 12).
    final roll = math.min(carrier + after, math.max(carrier, scene.frames.length - 1.0));
    final rest = g.copy(roll: roll);
    final gate = rest.frame(carrier.round());
    final cover = Cam(math.max(size.width / gate.width, size.height / gate.height), 0, 0);
    final coverCam = Cam(cover.scale, size.width / 2 - gate.center.dx * cover.scale, size.height / 2 - gate.center.dy * cover.scale);
    final view = ((head % math.max(1, map.perFrame) + 3) * 1.4).clamp(math.min(map.columns.toDouble(), 12.0), map.columns.toDouble());
    final zs = size.width / (gate.width * view / map.columns);
    final margin = 10 * clamp01(1 - (view - 12) / math.max(1, map.columns - 12));
    final zoom = Cam(zs, margin - gate.left * zs, (gate.height * zs < size.height ? (size.height - gate.height * zs) / 2 : margin) - gate.top * zs);
    final Cam cam;
    if (mode == CarrierMode.still || size.isEmpty) {
      cam = coverCam;
    } else if (seal) {
      final writing = Cam.lerp(zoom, Cam.identity, smooth(segment(p, 0.84, 0.94)));
      cam = Cam.lerp(Cam.lerp(coverCam, writing, smooth(segment(p, 0, 0.08))), coverCam, smooth(finish));
    } else {
      final reading = Cam.lerp(zoom, Cam.identity, smooth(segment(p, 0.22, 0.3)));
      cam = Cam.lerp(Cam.lerp(coverCam, reading, smooth(segment(p, 0, 0.04))), coverCam, math.max(smooth(segment(p, 0.68, 0.82)), smooth(finish)));
    }
    return FilmLayout._(size, cam, map, rest.bits, aspect, roll, write, mode == CarrierMode.reveal ? BitTimeline.liftClock(n) : null, head);
  }

  FilmLayout copy({double? roll}) => FilmLayout._(size, cam, map, bits, aspect, roll ?? this.roll, write, lift, head);

  final Size size;

  /// From the strip as laid out at rest to the screen.
  final Cam cam;
  final BlockMap map;
  final List<int> bits;
  final double aspect;

  /// Which frame sits in the gate (fractional while the strip runs).
  final double roll;
  final BitClock write;
  final BitClock? lift;
  final double head;

  int get count => bits.length;

  /// Height of each sprocket band.
  double get band => math.max(14.0, size.height * 0.1);
  double get frameH => math.max(1, size.height - 2 * band - 8);
  double get frameW => frameH * aspect;
  double get gap => 6;
  double get gateLeft => math.max(12.0, (size.width - frameW) / 2 - (frameW + gap) * 0.25);

  /// Frame [i] of the strip at rest (before the camera).
  Rect frame(int i) => Rect.fromLTWH(gateLeft + (i - roll) * (frameW + gap), band + 4, frameW, frameH);

  /// Block [j] of the written bits, at rest: its frame, then row by row from the top left.
  Rect blockAtRest(int j) {
    final f = map.frames[(j ~/ map.perFrame).clamp(0, map.frames.length - 1)];
    final k = j % map.perFrame;
    final r = frame(f);
    final w = r.width / map.columns, h = r.height / map.rows;
    return Rect.fromLTWH(r.left + (k % map.columns) * w, r.top + (k ~/ map.columns) * h, w, h);
  }

  Rect block(int j) => cam.rect(blockAtRest(j));

  Offset? bitCenter(int i) => i < 0 || i >= count ? null : block(i).center;
}

/// Sealing and revealing a video (spec/05-design-system.md § Movimiento,
/// spec/03-engine.md § Portador video).
///
/// The clip's real first frames run as a film strip. The engine writes one
/// bit per 8×8 block of the frames that carry (0, 3, 6…, only as many as the
/// bits need), row by row from the top left: the camera dives into that
/// corner of the frame in the gate, the bits land block by block, and it
/// pulls back to the strip as they speed up. The frames that hold bits
/// become key frames (■); the rest of the clip passes predicted (□), as the
/// engine encodes it. Revealing reads the same blocks, lets the bits go,
/// repairs and returns to the first frame.
///
/// A pure function of the hold [p], the clock [t], [working] and [finish].
class FilmPainter extends CustomPainter {
  FilmPainter({
    required this.mode,
    required this.p,
    required this.t,
    this.working = 0,
    this.finish = 0,
    this.scene = const CarrierScene(),
    this.images = const SceneImages(),
  });

  final CarrierMode mode;
  final double p;
  final double t;
  final double working;
  final double finish;
  final CarrierScene scene;
  final SceneImages images;

  /// One frame of every [every] carries bits (the engine's `EVERY`).
  static const every = 3;

  /// Carrier frames a long message fills, in the stand-in plan.
  static const written = 3;

  /// Blocks per side of a frame's 8×8 grid as drawn in previews.
  static const gridCols = 6;
  static const gridRows = 4;

  /// Frame [i] carries bits.
  static bool isCarrier(int i) => i >= 0 && i % every == 0;

  /// Frame [i] holds part of a long message: a key frame.
  static bool holdsBits(int i) => isCarrier(i) && i ~/ every < written;

  FilmLayout layout(Size size) => FilmLayout.of(size, scene, mode, p, finish, t, working);

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final g = layout(size);
    final live = 1 - finish;
    final env = mode == CarrierMode.seal ? smooth(segment(p, 0, 0.06)) : smooth(segment(p, 0, 0.04)) * (1 - smooth(segment(p, 0.78, 0.94)));
    final a = math.max(env, 0.35 * working) * live;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.bg);
    _strip(canvas, g, a);
    if (a > 0) {
      _grid(canvas, g, a);
      _outline(canvas, g, a);
      if (mode == CarrierMode.seal) {
        _seal(canvas, g, a);
      } else {
        _reveal(canvas, g, a);
      }
      if (working > 0) _encoding(canvas, g, working * live);
    }
    _pulse(canvas, g);
    canvas.restore();
  }

  /// The image of frame [i]: the hi-res first frame, then the strip.
  ui.Image? _image(int i) {
    if (i == 0 && images.photo != null) return images.photo;
    return i >= 0 && i < images.frames.length ? images.frames[i] : null;
  }

  /// The film: sprocket bands, the real frames, and each frame's mark.
  void _strip(Canvas canvas, FilmLayout g, double a) {
    final cam = g.cam;
    final band = Paint()..color = PvColors.surface1;
    final top = cam.rect(Rect.fromLTWH(-g.size.width, 0, g.size.width * 3, g.band));
    final bottom = cam.rect(Rect.fromLTWH(-g.size.width, g.size.height - g.band, g.size.width * 3, g.band));
    canvas.drawRect(top, band);
    canvas.drawRect(bottom, band);
    // Sprocket holes run with the film.
    final pitch = (g.frameW + g.gap) / 4, hole = g.band * 0.42;
    final first = ((-g.cam.dx / g.cam.scale - g.gateLeft) / pitch + g.roll * 4).floor() - 1;
    final holes = Paint()..color = PvColors.surface3;
    for (var k = first; k < first + (g.size.width / g.cam.scale / pitch).ceil() + 3; k++) {
      final x = g.gateLeft + (k - g.roll * 4) * pitch;
      for (final y in [(g.band - hole) / 2, g.size.height - (g.band + hole) / 2]) {
        canvas.drawRect(cam.rect(Rect.fromLTWH(x + (pitch - hole) / 2, y, hole, hole)), holes);
      }
    }
    final from = g.roll.floor() - 2;
    for (var i = math.max(0, from); i <= from + 6; i++) {
      final r = cam.rect(g.frame(i));
      if (r.right < 0 || r.left > g.size.width) continue;
      final image = _image(i);
      if (image != null) {
        final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
        canvas.drawImageRect(image, src, r, Paint()..filterQuality = g.block(0).width >= 10 ? FilterQuality.none : FilterQuality.medium);
      } else {
        paintTiles(canvas, r);
      }
      final key = g.map.frames.contains(i) && g.count > 0;
      final mark = Rect.fromLTWH(r.left + 6, r.top + 6, 8, 8);
      if (a > 0) {
        if (key) {
          Strokes.fill(canvas, mark.inflate(1), PvColors.accentLight, a);
        } else {
          Strokes.frame(canvas, mark, PvColors.ink, 0.8 * a, width: 1);
        }
      }
      if (i > 0) canvas.drawRect(Rect.fromLTWH(r.left - g.gap * cam.scale, r.top, g.gap * cam.scale, r.height), band);
    }
    // Frames not in the gate step back.
    if (a > 0) {
      final gate = cam.rect(g.frame(g.roll.round()));
      final shade = Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.45 * a));
      canvas.drawRect(Rect.fromLTRB(0, 0, gate.left, g.size.height), shade);
      canvas.drawRect(Rect.fromLTRB(gate.right, 0, g.size.width, g.size.height), shade);
      // The brackets frame the strip, not a close-up.
      _gate(canvas, gate, a * clamp01(2 - cam.scale));
    }
  }

  /// Corner brackets around the frame being written or read.
  void _gate(Canvas canvas, Rect gate, double a) {
    if (a <= 0) return;
    final r = gate.inflate(3);
    final arm = math.min(r.width, r.height) * 0.14;
    final paint = Paint()..color = PvColors.ink.withValues(alpha: clamp01(a));
    for (final (corner, dx, dy) in [(r.topLeft, 1.0, 1.0), (r.topRight, -1.0, 1.0), (r.bottomLeft, 1.0, -1.0), (r.bottomRight, -1.0, -1.0)]) {
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(arm * dx, 3 * dy)), paint);
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(3 * dx, arm * dy)), paint);
    }
  }

  /// The 8×8 lattice over the written band, once blocks are big enough.
  void _grid(Canvas canvas, FilmLayout g, double a) {
    if (g.count == 0) return;
    final b0 = g.block(0);
    if (b0.width < 6) return;
    final fade = clamp01((b0.width - 6) / 10) * a;
    final paint = Paint()
      ..color = PvColors.ink.withValues(alpha: clamp01(0.28 * fade))
      ..strokeWidth = 1;
    final f = g.cam.rect(g.frame(g.map.frames.first));
    final rows = math.min(g.map.rows, (g.count / g.map.columns).ceil() + 1);
    final bottom = f.top + rows * b0.height;
    for (var c = 0; c <= g.map.columns; c++) {
      final x = f.left + c * b0.width;
      if (x < -1 || x > g.size.width + 1) continue;
      canvas.drawLine(Offset(x, f.top), Offset(x, bottom), paint);
    }
    for (var r = 0; r <= rows; r++) {
      final y = f.top + r * b0.height;
      if (y > g.size.height) break;
      canvas.drawLine(Offset(math.max(0, f.left), y), Offset(math.min(g.size.width, f.right), y), paint);
    }
  }

  /// The exact region the bits take in each carrier frame.
  void _outline(Canvas canvas, FilmLayout g, double a) {
    for (var k = 0; k < g.map.frames.length; k++) {
      final n = (g.count - k * g.map.perFrame).clamp(0, g.map.perFrame);
      if (n == 0) break;
      final full = n ~/ g.map.columns, rest = n % g.map.columns;
      final first = g.block(k * g.map.perFrame);
      final f = g.cam.rect(g.frame(g.map.frames[k]));
      if (full > 0) Strokes.dashed(canvas, Rect.fromLTWH(f.left, f.top, f.width, full * first.height), PvColors.accentLight, 0.8 * a);
      if (rest > 0) Strokes.dashed(canvas, Rect.fromLTWH(f.left, f.top + full * first.height, rest * first.width, first.height), PvColors.accentLight, 0.8 * a);
    }
  }

  void _block(Canvas canvas, FilmLayout g, int j, double fresh, double a) {
    final r = g.block(j);
    if (r.right < 0 || r.left > g.size.width || r.bottom < 0 || r.top > g.size.height) return;
    final bit = g.bits[j];
    if (r.width >= 14) {
      Strokes.fill(canvas, r, BitGlyphs.color(bit), (0.16 + 0.5 * fresh) * a);
      final px = (r.width / 8).floorToDouble().clamp(1.0, 6.0);
      BitGlyphs.draw(canvas, r.center, bit, px, PvColors.bg, 0.55 * a);
      BitGlyphs.draw(canvas, r.center - const Offset(1, 1), bit, px, BitGlyphs.color(bit), a);
    } else {
      canvas.drawRect(r.deflate(r.width > 3 ? 0.5 : 0), Paint()..color = BitGlyphs.color(bit).withValues(alpha: clamp01((0.5 + 0.45 * fresh) * a)));
    }
  }

  void _head(Canvas canvas, FilmLayout g, int j, double a) {
    if (j < 0 || j >= g.count) return;
    final r = g.block(j);
    final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
    Strokes.fill(canvas, r, PvColors.accentLight, (0.35 + 0.35 * beat) * a);
    Strokes.frame(canvas, r.inflate(2), PvColors.ink, a);
  }

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, FilmLayout g, double a) {
    final head = g.head;
    final glow = 6 + head * 0.05;
    for (var j = 0; j < math.min(g.count, head.ceil()); j++) {
      final landed = segment(p, g.write.at(j) + BitTimeline.span * 0.6, g.write.at(j) + BitTimeline.span);
      _block(canvas, g, j, 1 - clamp01((head - j) / glow), a * landed);
    }
    if (head < g.count) _head(canvas, g, head.floor(), a);
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, FilmLayout g, double a) {
    final head = g.head;
    final lift = g.lift!.head(p);
    for (var j = 0; j < math.min(g.count, head.ceil()); j++) {
      final gone = j < lift ? clamp01((p - g.lift!.at(j)) / BitTimeline.span) : 0.0;
      _block(canvas, g, j, 1 - clamp01((head - j) / (6 + head * 0.05)), a * (1 - 0.7 * gone));
    }
    if (head < g.count && p < 0.24) _head(canvas, g, head.floor(), a);
    final repairEnv = smooth(segment(p, 0.46, 0.52)) * (1 - smooth(segment(p, 0.66, 0.72)));
    if (repairEnv > 0) {
      final gate = g.cam.rect(g.frame(g.map.frames.first));
      Strokes.scanRow(canvas, gate, gate.top + segment(p, 0.46, 0.70) * gate.height, repairEnv * a);
    }
  }

  /// While the engine encodes: a line runs down the frame in the gate.
  void _encoding(Canvas canvas, FilmLayout g, double a) {
    final gate = g.cam.rect(g.frame(g.roll.round()));
    final y = gate.top + (PvMotion.ambient ? (t * 0.7) % 1.0 : 0.5) * gate.height;
    Strokes.scanRow(canvas, gate, y, 0.8 * a);
  }

  /// One expanding frame of light as the overlay leaves.
  void _pulse(Canvas canvas, FilmLayout g) {
    if (finish <= 0 || finish >= 1) return;
    final gate = g.cam.rect(g.frame(g.roll.round()));
    final r = Rect.lerp(gate, (Offset.zero & g.size).inflate(8), smooth(finish))!;
    Strokes.frame(canvas, r, PvColors.accentLight, 0.8 * (1 - finish), width: 3);
  }

  @override
  bool shouldRepaint(FilmPainter old) =>
      old.p != p || old.t != t || old.mode != mode || old.working != working || old.finish != finish || old.scene != scene || old.images != images;
}
