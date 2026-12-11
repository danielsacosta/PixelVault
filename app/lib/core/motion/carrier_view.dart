import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../engine/engine_gateway.dart';
import '../design/tokens.dart';
import 'bit_stream.dart';
import 'film_painter.dart';
import 'motion.dart';
import 'scene.dart';
import 'sound_painter.dart';
import 'strokes.dart';

/// What the carrier is doing.
enum CarrierMode {
  /// Just the photo (or the empty frame).
  still,

  /// Hiding: the real bits are written where the engine writes them.
  seal,

  /// Revealing: read, extract, repair, decrypt.
  reveal,
}

/// What carries the message. Each one has its own animation, drawn from
/// what the engine really does with it.
enum CarrierKind {
  /// 8×8 blocks of a photo ([CarrierPainter]).
  photo,

  /// Cells of a sound: time blocks × voice bands ([SoundPainter]).
  audio,

  /// Blocks of the carrier frames of a video ([FilmPainter]).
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

/// The carrier with the message moving through it
/// (spec/05-design-system.md § Movimiento).
///
/// Everything is a function of the hold progress [progress] **and** a clock:
/// the clock keeps light moving while the hold pauses or while the engine
/// works, so the animation never freezes or cuts. When [done] turns true the
/// overlay settles out with one last pulse instead of disappearing at once.
///
/// With a [scene] the animation is the real one: its bits, at the places
/// and in the order the engine uses, over the real pixels, waveform or
/// frames. [link] tells a [BitStage] where each bit is on screen.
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
    this.scene = const CarrierScene(),
    this.link,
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

  /// The real bits, where they go and the media they go into.
  final CarrierScene scene;
  final BitLink? link;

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
  SceneImages _images = const SceneImages();

  bool get _active => widget.mode != CarrierMode.still && !widget.done;

  @override
  void initState() {
    super.initState();
    _sync();
    if (widget.done) _finish.value = 1;
    _decode();
    widget.link?.attach(_target);
  }

  @override
  void didUpdateWidget(CarrierView old) {
    super.didUpdateWidget(old);
    _sync();
    if (widget.done && !old.done) _finish.forward(from: 0);
    if (!widget.done && old.done) _finish.value = 0;
    if (old.photo != widget.photo || old.scene.frames != widget.scene.frames) _decode();
    if (old.link != widget.link) {
      old.link?.detach(_target);
      widget.link?.attach(_target);
    }
  }

  /// Decodes the photo and the film strip, so the painter can draw them at
  /// any zoom with their real pixels.
  Future<void> _decode() async {
    final photo = widget.photo, frames = widget.scene.frames;
    Future<ui.Image?> one(Uint8List bytes) async {
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        return (await codec.getNextFrame()).image;
      } on Object {
        return null;
      }
    }

    final decodedPhoto = photo == null ? null : await one(photo);
    final decodedFrames = <ui.Image>[];
    for (final f in frames) {
      final image = await one(f);
      if (image != null) decodedFrames.add(image);
    }
    if (!mounted || widget.photo != photo || widget.scene.frames != frames) return;
    setState(() => _images = SceneImages(photo: decodedPhoto, frames: decodedFrames));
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
    widget.link?.detach(_target);
    _clock.dispose();
    _finish.dispose();
    super.dispose();
  }

  double get _finishValue => widget.done ? _finish.value : 0;

  /// Where written bit [i] is on screen now, in global coordinates.
  Offset? _target(int i) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final local = switch (_painter(_finishValue)) {
      final CarrierPainter p => p.layout(box.size).bitCenter(i),
      final SoundPainter p => p.layout(box.size).bitCenter(i),
      final FilmPainter p => p.layout(box.size).bitCenter(i),
      _ => null,
    };
    return local == null ? null : box.localToGlobal(local);
  }

  CustomPainter _painter(double finish) {
    final (mode, p, working) = (widget.mode, widget.progress, widget.working ? 1.0 : 0.0);
    final s = widget.spectrum;
    return switch (widget.kind) {
      CarrierKind.photo => CarrierPainter(mode: mode, p: p, t: _t, working: working, finish: finish, scene: widget.scene, images: _images),
      CarrierKind.audio => SoundPainter(
        mode: mode,
        p: p,
        t: _t,
        working: working,
        finish: finish,
        levels: s?.levels,
        columns: s?.columns ?? 0,
        rows: s?.rows ?? 0,
        scene: widget.scene,
      ),
      CarrierKind.video => FilmPainter(mode: mode, p: p, t: _t, working: working, finish: finish, scene: widget.scene, images: _images),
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
            builder: (_, _) => CustomPaint(painter: _painter(_finishValue)),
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
  void paint(Canvas canvas, Size size) => paintTiles(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_EmptyFrame oldDelegate) => false;
}

/// Checkered dim tiles over [r].
void paintTiles(Canvas canvas, Rect r) {
  final cell = math.max(8.0, r.width / 12);
  for (var y = r.top, row = 0; y < r.bottom; y += cell, row++) {
    for (var x = r.left, c = 0; x < r.right; x += cell, c++) {
      final shade = (row + c).isEven ? PvColors.surface2 : PvColors.surface1;
      canvas.drawRect(Rect.fromLTWH(x, y, math.min(cell, r.right - x) + 0.5, math.min(cell, r.bottom - y) + 0.5), Paint()..color = shade);
    }
  }
}

/// Where everything of a photo seal or reveal is at one moment: the camera
/// over the photo, the blocks and how far the bits have gone.
class PhotoLayout {
  PhotoLayout._(this.size, this.cam, this.map, this.bits, this.width, this.height, this.write, this.read, this.lift);

  factory PhotoLayout.of(Size size, CarrierScene scene, CarrierMode mode, double p, double finish) {
    final exact = scene.exact && scene.map is BlockMap;
    var w = scene.width, h = scene.height;
    final real = exact ? scene.map! as BlockMap : null;
    if (w <= 0 || h <= 0) {
      w = real == null ? math.max(8, size.width.round()) : real.columns * 8;
      h = real == null ? math.max(8, size.height.round()) : real.rows * 8;
    }
    final map = real ?? DemoPlans.blocks(w, h);
    // No plan yet: no bits. Only what the engine gave is drawn as bits.
    final bits = exact ? scene.written! : const <int>[];
    final n = math.min(bits.length, map.perFrame);
    final seal = mode == CarrierMode.seal;
    final write = seal ? BitTimeline.sealClock(n) : BitTimeline.readClock(n);
    final lift = BitTimeline.liftClock(n);
    final head = mode == CarrierMode.still ? 0.0 : write.head(p);
    final cover = Cam.cover(size, w.toDouble(), h.toDouble());
    final fit = _zoom(size, w, h, map.columns.toDouble(), map.columns);
    final follow = _zoom(size, w, h, _view(head, map.columns), map.columns);
    final Cam cam;
    if (mode == CarrierMode.still || size.isEmpty) {
      cam = cover;
    } else if (seal) {
      final writing = Cam.lerp(follow, fit, smooth(segment(p, 0.86, 0.96)));
      cam = Cam.lerp(Cam.lerp(cover, writing, smooth(segment(p, 0, 0.08))), cover, smooth(finish));
    } else {
      final reading = Cam.lerp(follow, fit, smooth(segment(p, 0.22, 0.3)));
      cam = Cam.lerp(Cam.lerp(cover, reading, smooth(segment(p, 0, 0.04))), cover, math.max(smooth(segment(p, 0.68, 0.82)), smooth(finish)));
    }
    return PhotoLayout._(size, cam, map, bits.sublist(0, n), w, h, write, mode == CarrierMode.reveal ? lift : null, head);
  }

  /// Blocks across the screen while following the write head: close on the
  /// first bits, pulling back as they speed up, never past the photo's width.
  static double _view(double head, int columns) {
    final start = math.min(columns.toDouble(), 12.0);
    return ((head + 3) * 1.4).clamp(start, columns.toDouble());
  }

  /// Camera showing [view] blocks across, from the photo's top-left corner
  /// (where the engine starts writing), with a small margin while close.
  static Cam _zoom(Size size, int w, int h, double view, int columns) {
    final s = size.width / (view * 8);
    final close = columns <= 12 ? 0.0 : 1 - (view - 12) / (columns - 12);
    final margin = 10 * clamp01(close);
    final dy = h * s < size.height ? (size.height - h * s) / 2 : margin;
    return Cam(s, margin, dy);
  }

  final Size size;
  final Cam cam;
  final BlockMap map;

  /// The bits, in block order (what each block holds).
  final List<int> bits;
  final int width;
  final int height;

  /// When each block is written (seal) or read (reveal).
  final BitClock write;

  /// Reveal only: when each bit leaves its block for the text.
  final BitClock? read;

  /// Blocks written or read so far.
  final double lift;

  int get count => bits.length;

  /// Screen pixels per block side.
  double get blockSide => 8 * cam.scale;

  Rect get photo => cam.rect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));

  Rect block(int j) => cam.rect(Rect.fromLTWH((j % map.columns) * 8.0, (j ~/ map.columns) * 8.0, 8, 8));

  Offset? bitCenter(int i) => i < 0 || i >= count ? null : block(i).center;
}

/// Sealing and revealing a photo (spec/05-design-system.md § Movimiento,
/// spec/03-engine.md § Portador imagen).
///
/// The engine writes one bit per 8×8 block, row by row from the top-left
/// corner. So the camera dives into that corner, where the real pixels show
/// as blocks; each bit lands in its own block as the digit it is, and the
/// camera pulls back as the bits speed up until the whole written band is in
/// view. Revealing reads the same blocks in the same order, lets each bit go
/// to the text, repairs and returns to the photo as it was.
///
/// A pure function of the hold [p], the clock [t], [working] and [finish].
class CarrierPainter extends CustomPainter {
  CarrierPainter({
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

  static const cols = 16;

  /// Stable pseudo-random value in [0, 1) for a cell.
  static double hash(int k) => Strokes.hash(k);

  /// A received photo may be a few pixels wider than its whole blocks: its
  /// real size keeps the blocks on the right pixels.
  PhotoLayout layout(Size size) {
    final photo = images.photo;
    final s = scene.width <= 0 && photo != null ? scene.withSize(photo.width, photo.height) : scene;
    return PhotoLayout.of(size, s, mode, p, finish);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == CarrierMode.still || size.isEmpty) return;
    final g = layout(size);
    final live = 1 - finish;
    final env = mode == CarrierMode.seal ? smooth(segment(p, 0, 0.06)) : smooth(segment(p, 0, 0.04)) * (1 - smooth(segment(p, 0.78, 0.94)));
    final a = math.max(env, 0.35 * working) * live;
    // Until the photo is decoded, the one under the overlay shows as it is.
    if (images.photo == null && a <= 0) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.bg);
    paintPhoto(canvas, g.photo, images.photo, g.blockSide);
    if (a > 0) {
      _veil(canvas, g, a);
      _grid(canvas, g, a);
      _outline(canvas, g, a);
      if (mode == CarrierMode.seal) {
        _seal(canvas, g, a);
      } else {
        _reveal(canvas, g, a);
      }
      if (working > 0) _shimmer(canvas, g, working * live);
    }
    _pulse(canvas, g);
    canvas.restore();
  }

  /// The real pixels: hard-edged once a block is big enough to see.
  static void paintPhoto(Canvas canvas, Rect dst, ui.Image? image, double blockSide) {
    if (image == null) {
      paintTiles(canvas, dst);
      return;
    }
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    canvas.drawImageRect(image, src, dst, Paint()..filterQuality = blockSide >= 10 ? FilterQuality.none : FilterQuality.medium);
  }

  /// Dims the photo, more outside the rows that carry the message.
  void _veil(Canvas canvas, PhotoLayout g, double a) {
    final rows = (g.count / g.map.columns).ceil();
    final band = Rect.fromLTWH(g.photo.left, g.photo.top, g.photo.width, rows * g.blockSide);
    final dim = Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.5 * a));
    canvas.drawRect(Rect.fromLTRB(0, band.bottom, g.size.width, g.size.height), dim);
    canvas.drawRect(Rect.fromLTRB(0, 0, g.size.width, band.top), dim);
    canvas.drawRect(band, Paint()..color = PvColors.bg.withValues(alpha: clamp01(0.2 * a)));
  }

  /// Visible block range of the written rows, to skip what is off screen.
  (int, int) _visible(PhotoLayout g) {
    final side = g.blockSide;
    final top = ((0 - g.cam.dy) / side).floor().clamp(0, g.map.rows);
    final bottom = ((g.size.height - g.cam.dy) / side).ceil().clamp(0, g.map.rows);
    return (top * g.map.columns, math.min(g.count, bottom * g.map.columns));
  }

  /// The 8×8 lattice over the written band, once blocks are big enough to tell apart.
  void _grid(Canvas canvas, PhotoLayout g, double a) {
    final side = g.blockSide;
    if (side < 6) return;
    final rows = (g.count / g.map.columns).ceil() + 1;
    final fade = clamp01((side - 6) / 10) * a;
    final paint = Paint()
      ..color = PvColors.ink.withValues(alpha: clamp01(0.28 * fade))
      ..strokeWidth = 1;
    final photo = g.photo;
    final bottom = math.min(photo.bottom, photo.top + rows * side);
    for (var c = 0; c <= g.map.columns; c++) {
      final x = photo.left + c * side;
      if (x < -1 || x > g.size.width + 1) continue;
      canvas.drawLine(Offset(x, photo.top), Offset(x, bottom), paint);
    }
    for (var r = 0; r <= rows; r++) {
      final y = photo.top + r * side;
      if (y > g.size.height + 1) break;
      canvas.drawLine(Offset(math.max(0, photo.left), y), Offset(math.min(g.size.width, photo.right), y), paint);
    }
  }

  /// The exact region the bits take: full rows plus the start of one more.
  void _outline(Canvas canvas, PhotoLayout g, double a) {
    final full = g.count ~/ g.map.columns, rest = g.count % g.map.columns;
    final side = g.blockSide;
    final photo = g.photo;
    if (full > 0) Strokes.dashed(canvas, Rect.fromLTWH(photo.left, photo.top, g.map.columns * side, full * side), PvColors.accentLight, 0.8 * a);
    if (rest > 0) Strokes.dashed(canvas, Rect.fromLTWH(photo.left, photo.top + full * side, rest * side, side), PvColors.accentLight, 0.8 * a);
  }

  /// A written (or read) block: its digit when big, its colour when small.
  void _block(Canvas canvas, PhotoLayout g, int j, double fresh, double a) {
    final r = g.block(j);
    if (r.right < 0 || r.left > g.size.width || r.bottom < 0 || r.top > g.size.height) return;
    final bit = g.bits[j];
    final side = r.width;
    if (side >= 14) {
      Strokes.fill(canvas, r, BitGlyphs.color(bit), (0.16 + 0.5 * fresh) * a);
      BitGlyphs.draw(canvas, r.center, bit, (side / 8).floorToDouble().clamp(1, 6), PvColors.bg, 0.55 * a);
      BitGlyphs.draw(canvas, r.center - const Offset(1, 1), bit, (side / 8).floorToDouble().clamp(1, 6), BitGlyphs.color(bit), a);
    } else {
      canvas.drawRect(r.deflate(side > 3 ? 0.5 : 0), Paint()..color = BitGlyphs.color(bit).withValues(alpha: clamp01((0.5 + 0.45 * fresh) * a)));
    }
  }

  void _head(Canvas canvas, PhotoLayout g, int j, double a) {
    if (j < 0 || j >= g.count) return;
    final r = g.block(j);
    final beat = PvMotion.ambient ? 0.5 + 0.5 * math.sin(t * 12) : 1.0;
    Strokes.fill(canvas, r, PvColors.accentLight, (0.35 + 0.35 * beat) * a);
    Strokes.frame(canvas, r.inflate(2), PvColors.ink, a);
    if (r.width >= 10) {
      // Guides along the block's row and column, like a cursor.
      final guide = Paint()..color = PvColors.accentLight.withValues(alpha: clamp01(0.35 * a));
      canvas.drawRect(Rect.fromLTRB(0, r.center.dy - 0.5, g.size.width, r.center.dy + 0.5), guide);
      canvas.drawRect(Rect.fromLTRB(r.center.dx - 0.5, 0, r.center.dx + 0.5, g.size.height), guide);
    }
  }

  // ── Seal ──────────────────────────────────────────────────────────────

  void _seal(Canvas canvas, PhotoLayout g, double a) {
    final head = g.lift;
    final (from, to) = _visible(g);
    final glow = 6 + head * 0.05;
    for (var j = from; j < math.min(to, head.ceil()); j++) {
      // A block shows its bit as the bit lands in it.
      final landed = segment(p, g.write.at(j) + BitTimeline.span * 0.6, g.write.at(j) + BitTimeline.span);
      final fresh = 1 - clamp01((head - j) / glow);
      _block(canvas, g, j, fresh, a * landed);
    }
    if (head < g.count) _head(canvas, g, head.floor(), a);
    // Closing: a band of light runs over the written rows as the seal locks in.
    final sweep = smooth(segment(p, 0.88, 1));
    if (sweep > 0 && sweep < 1) _sweep(canvas, g, sweep, a);
  }

  // ── Reveal ────────────────────────────────────────────────────────────

  void _reveal(Canvas canvas, PhotoLayout g, double a) {
    final head = g.lift;
    final lift = g.read!.head(p);
    final (from, to) = _visible(g);
    for (var j = from; j < math.min(to, head.ceil()); j++) {
      final gone = j < lift ? clamp01((p - g.read!.at(j)) / BitTimeline.span) : 0.0;
      final fresh = 1 - clamp01((head - j) / (6 + head * 0.05));
      _block(canvas, g, j, fresh, a * (1 - 0.7 * gone));
    }
    if (head < g.count && p < 0.24) _head(canvas, g, head.floor(), a);
    // Repair: a slow light runs over the band, sand first, then clear.
    final repairEnv = smooth(segment(p, 0.46, 0.52)) * (1 - smooth(segment(p, 0.66, 0.72)));
    if (repairEnv > 0) {
      final x = segment(p, 0.46, 0.70) * 1.2 - 0.1;
      _sweep(canvas, g, x, repairEnv * a, sand: true);
    }
  }

  /// A vertical band of light crossing the written rows at [x] (0–1).
  void _sweep(Canvas canvas, PhotoLayout g, double x, double a, {bool sand = false}) {
    final photo = g.photo;
    final rows = (g.count / g.map.columns).ceil();
    final band = Rect.fromLTWH(photo.left, photo.top, photo.width, rows * g.blockSide);
    final at = band.left + x * band.width;
    final width = math.max(18.0, band.width * 0.08);
    final glow = Rect.fromLTRB(at - width, band.top, at, band.bottom);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          colors: [
            (sand ? PvColors.sand : PvColors.accentLight).withValues(alpha: 0),
            (sand ? PvColors.sand : PvColors.accentLight).withValues(alpha: clamp01(0.55 * a)),
          ],
        ).createShader(glow),
    );
  }

  /// While the engine works: the written band breathes.
  void _shimmer(Canvas canvas, PhotoLayout g, double a) {
    final x = PvMotion.ambient ? (t * 0.5) % 1.0 : 0.5;
    _sweep(canvas, g, x * 1.2 - 0.1, 0.6 * a);
  }

  /// One last light over the band as the overlay leaves.
  void _pulse(Canvas canvas, PhotoLayout g) {
    if (finish <= 0 || finish >= 1) return;
    _sweep(canvas, g, smooth(finish) * 1.2 - 0.1, 0.8 * (1 - finish));
  }

  @override
  bool shouldRepaint(CarrierPainter old) =>
      old.p != p || old.t != t || old.mode != mode || old.working != working || old.finish != finish || old.scene != scene || old.images != images;
}
