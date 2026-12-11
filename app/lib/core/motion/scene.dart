import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../engine/engine_gateway.dart';
import '../design/tokens.dart';
import 'motion.dart';

/// What a carrier animation draws: the real bits and where the engine puts
/// them (spec/03-engine.md § Plan), and the real media they go into.
///
/// Without a [map] (before the engine answers, or in previews) the painters
/// draw a stand-in plan of the same shape, so nothing jumps when it arrives.
class CarrierScene {
  const CarrierScene({this.map, this.written, this.width = 0, this.height = 0, this.frames = const [], this.clip});

  /// Where each written bit goes, in order.
  final CarrierMap? map;

  /// The written bits (0/1), in [map] order.
  final List<int>? written;

  /// Pixel size of the photo or video frame [map] counts blocks over.
  final int width;
  final int height;

  /// Encoded first frames of a video (its film strip).
  final List<Uint8List> frames;

  /// The audio clip: real waveform and block spectrogram.
  final AudioClip? clip;

  bool get exact => map != null && written != null && written!.isNotEmpty;

  /// The same scene over media of [w]×[h] pixels.
  CarrierScene withSize(int w, int h) => CarrierScene(map: map, written: written, width: w, height: h, frames: frames, clip: clip);
}

/// The images a scene needs, decoded once by the carrier view.
class SceneImages {
  const SceneImages({this.photo, this.frames = const []});

  /// The photo, or a video's first frame.
  final ui.Image? photo;
  final List<ui.Image> frames;
}

/// A uniform scale plus a shift: where a point of the media lands on screen.
@immutable
class Cam {
  const Cam(this.scale, this.dx, this.dy);

  static const identity = Cam(1, 0, 0);

  final double scale;
  final double dx;
  final double dy;

  Offset apply(Offset o) => Offset(o.dx * scale + dx, o.dy * scale + dy);
  Rect rect(Rect r) => Rect.fromLTWH(r.left * scale + dx, r.top * scale + dy, r.width * scale, r.height * scale);

  /// Interpolates so a fixed point moves in a straight line and the zoom feels even.
  static Cam lerp(Cam a, Cam b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    // Geometric zoom (halfway between ×1 and ×4 is ×2); the shift follows the
    // zoom, so the point both cameras agree on stays still.
    final s = math.exp(ui.lerpDouble(math.log(a.scale), math.log(b.scale), t)!);
    final w = (b.scale - a.scale).abs() < 1e-9 ? t : (s - a.scale) / (b.scale - a.scale);
    return Cam(s, ui.lerpDouble(a.dx, b.dx, w)!, ui.lerpDouble(a.dy, b.dy, w)!);
  }

  /// [content] of [w]×[h] covering [box], centred.
  static Cam cover(Size box, double w, double h) {
    final s = math.max(box.width / w, box.height / h);
    return Cam(s, (box.width - w * s) / 2, (box.height - h * s) / 2);
  }

  @override
  bool operator ==(Object other) => other is Cam && other.scale == scale && other.dx == dx && other.dy == dy;

  @override
  int get hashCode => Object.hash(scale, dx, dy);
}

/// When each bit is written (or read): slowly at first, so the first bits
/// can be followed one by one, then faster and faster. Only the pace is
/// eased; the order is the engine's.
class BitClock {
  BitClock(this.count, this.from, this.to) : _k = count < 16 ? 1.0 : math.max(1.0, math.log(count) * 0.9);

  final int count;
  final double from;
  final double to;
  final double _k;

  double _w(double q) => (math.exp(_k * q) - 1) / (math.exp(_k) - 1);
  double _inverse(double x) => math.log(1 + x * (math.exp(_k) - 1)) / _k;

  /// Bits done at progress [p] (fractional).
  double head(double p) => count * _w(segment(p, from, to));

  /// The progress at which bit [i] goes.
  double at(int i) => from + (to - from) * _inverse(clamp01(i / math.max(1, count)));
}

/// The same windows of progress for every carrier, so the text, the bits in
/// flight and the carrier stay in step (spec/05-design-system.md § 4b).
abstract final class BitTimeline {
  /// Seal: the text turns into its bits.
  static const cipher = (0.0, 0.08);

  /// Seal: bits leave the text and are written, one by one, in order.
  static const write = (0.08, 0.86);

  /// Reveal: the carrier is read, in the same order.
  static const read = (0.03, 0.22);

  /// Reveal: each bit read leaves the carrier for the text.
  static const lift = (0.22, 0.46);

  /// Reveal: the bits turn back into letters.
  static const plain = (0.70, 0.90);

  /// Progress a bit takes to fly between the text and the carrier.
  static const span = 0.05;

  static BitClock sealClock(int count) => BitClock(count, write.$1, write.$2);
  static BitClock readClock(int count) => BitClock(count, read.$1, read.$2);
  static BitClock liftClock(int count) => BitClock(count, lift.$1, lift.$2);
}

/// One bit in flight between the text and the carrier.
class Flight {
  const Flight(this.index, this.f);

  /// Which written bit.
  final int index;

  /// 0 when it leaves, 1 when it lands.
  final double f;
}

/// The bits in flight at progress [p]: each one leaves at `clock.at(i)` and
/// takes [span] of progress. At most [most] are returned, spread evenly.
List<Flight> flightsAt(BitClock clock, double p, {double span = BitTimeline.span, int most = 90}) {
  if (clock.count == 0) return const [];
  final lo = clock.head(p - span).floor().clamp(0, clock.count);
  final hi = clock.head(p).ceil().clamp(0, clock.count);
  final n = hi - lo;
  if (n <= 0) return const [];
  final stride = (n / most).ceil();
  return [
    for (var i = lo; i < hi; i += stride)
      if (p >= clock.at(i)) Flight(i, clamp01((p - clock.at(i)) / span)),
  ];
}

/// Pixel digits: a 3×5 grid each, the same in the text, in flight and in
/// the blocks, so a bit looks the same wherever it is.
abstract final class BitGlyphs {
  static const _zero = [0x7, 0x5, 0x5, 0x5, 0x7];
  static const _one = [0x2, 0x6, 0x2, 0x2, 0x7];

  /// The colour of a bit: light for 1, accent for 0.
  static Color color(int bit) => bit == 1 ? PvColors.ink : PvColors.accent;

  /// Draws [bit] centred on [at], [px] screen pixels per glyph pixel.
  static void draw(Canvas canvas, Offset at, int bit, double px, Color c, double a) {
    if (a <= 0 || px <= 0) return;
    final rows = bit == 1 ? _one : _zero;
    final paint = Paint()..color = c.withValues(alpha: clamp01(a));
    final left = at.dx - 1.5 * px, top = at.dy - 2.5 * px;
    for (var y = 0; y < 5; y++) {
      for (var x = 0; x < 3; x++) {
        if (rows[y] >> (2 - x) & 1 == 1) canvas.drawRect(Rect.fromLTWH(left + x * px, top + y * px, px, px), paint);
      }
    }
  }
}

/// The shape of a plan, for framing the carrier before the engine has
/// planned or read anything. It never carries bits: only real ones are drawn.
abstract final class DemoPlans {
  /// Blocks of a photo or a video frame.
  static BlockMap blocks(int width, int height) => BlockMap(columns: math.max(1, width ~/ 8), rows: math.max(1, height ~/ 8), frames: const [0]);

  /// The voice-note-proof layout: 3 bands, pilots every 4 blocks, cells
  /// interleaved inside chunks of 16 blocks.
  static CellMap cells(int written) {
    // `Layout::cell` in pv_core: band by band inside each chunk, blocks
    // scattered with a stride of 5, skipping every pilot.
    const chunk = 16, stride = 5, bands = 3, pilotEvery = 4, per = pilotEvery - 1;
    const d = chunk ~/ pilotEvery * per, n = d * bands;
    final cells = <int>[];
    for (var i = 0; i < written; i++) {
      final c = i ~/ n, j = i % n, band = j ~/ d;
      final m = (j % d * stride + band) % d;
      cells.addAll([c * chunk + m + m ~/ per + 1, band]);
    }
    return CellMap(blockMs: 120, bands: const [(300, 1000), (1000, 1800), (1800, 2800)], pilotEvery: pilotEvery, chunkBlocks: chunk, cells: cells);
  }
}
