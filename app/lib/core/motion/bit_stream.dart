import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'motion.dart';
import 'scene.dart';

/// Where a bit is on screen, at both ends of its flight: in the text
/// ([BitTape]) and in the carrier ([CarrierView]). Each registers itself;
/// the [BitStage] asks both every frame, so bits leave from the digit they
/// are and land on the block, cell or frame they go to.
class BitLink {
  final _targets = <Offset? Function(int)>[];
  final _sources = <Offset? Function(int)>[];

  void attach(Offset? Function(int) target) => _targets.add(target);
  void detach(Offset? Function(int) target) => _targets.remove(target);
  void attachSource(Offset? Function(int) source) => _sources.add(source);
  void detachSource(Offset? Function(int) source) => _sources.remove(source);

  /// Global position of written bit [i] in the carrier.
  Offset? target(int i) => _targets.isEmpty ? null : _targets.last(i);

  /// Global position of bit [i] in the text.
  Offset? source(int i) => _sources.isEmpty ? null : _sources.last(i);
}

/// Wraps a screen's body and draws the bits travelling between the text and
/// the carrier on top of both (spec/05-design-system.md § 4b).
class BitStage extends StatefulWidget {
  const BitStage({super.key, required this.link, required this.bits, required this.mode, required this.p, required this.child});

  final BitLink link;

  /// The written bits, in carrier order. Empty draws nothing.
  final List<int> bits;

  /// Seal: text → carrier. Reveal: carrier → text.
  final BitDirection mode;
  final double p;
  final Widget child;

  @override
  State<BitStage> createState() => _BitStageState();
}

/// Which way bits travel.
enum BitDirection { seal, reveal }

class _BitStageState extends State<BitStage> {
  final _canvas = GlobalKey();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            key: _canvas,
            painter: FlightPainter(link: widget.link, bits: widget.bits, mode: widget.mode, p: widget.p, origin: _origin),
          ),
        ),
      ),
    ],
  );

  /// Turns a global point into this stage's coordinates.
  Offset? _origin(Offset global) {
    final box = _canvas.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.globalToLocal(global);
  }
}

/// The bits in flight at one moment. Pure but for the two ends it asks the
/// [link] for, so tests can paint any moment.
class FlightPainter extends CustomPainter {
  FlightPainter({required this.link, required this.bits, required this.mode, required this.p, required this.origin});

  final BitLink link;
  final List<int> bits;
  final BitDirection mode;
  final double p;
  final Offset? Function(Offset global) origin;

  /// The flights at [p]: when sealing, every bit leaves as the write clock
  /// passes it; when revealing, as the lift clock does.
  static List<Flight> flights(int count, BitDirection mode, double p) =>
      flightsAt(mode == BitDirection.seal ? BitTimeline.sealClock(count) : BitTimeline.liftClock(count), p);

  @override
  void paint(Canvas canvas, Size size) {
    if (bits.isEmpty || size.isEmpty) return;
    for (final f in flights(bits.length, mode, p)) {
      final (a, b) = (link.source(f.index), link.target(f.index));
      if (a == null || b == null) continue;
      final (text, carrier) = (origin(a), origin(b));
      if (text == null || carrier == null) continue;
      final (from, to) = mode == BitDirection.seal ? (text, carrier) : (carrier, text);
      _bit(canvas, from, to, f.f, bits[f.index]);
    }
  }

  /// One bit along an arc: it rises out of where it is, then curves into
  /// where it goes, shrinking from a text digit to a block.
  void _bit(Canvas canvas, Offset from, Offset to, double f, int bit) {
    final e = easeInOut(f);
    final lift = math.min(48.0, (from - to).distance * 0.25);
    final control = Offset(from.dx, math.min(from.dy, to.dy) - lift);
    final q = 1 - e;
    final at = from * (q * q) + control * (2 * q * e) + to * (e * e);
    final big = mode == BitDirection.seal ? 3.0 : 1.5, small = mode == BitDirection.seal ? 1.5 : 3.0;
    final px = lerp(big, small, e).roundToDouble().clamp(1.0, 3.0);
    final a = mode == BitDirection.seal ? 1 - smooth(segment(f, 0.8, 1)) : smooth(segment(f, 0, 0.2));
    BitGlyphs.draw(canvas, at + const Offset(1, 1), bit, px, PvColors.bg, 0.6 * a);
    BitGlyphs.draw(canvas, at, bit, px, BitGlyphs.color(bit), a);
  }

  @override
  bool shouldRepaint(FlightPainter old) => old.p != p || old.bits != bits || old.mode != mode || old.link != link;
}

/// The message as its bits: the text box where the message turns into the
/// real bits the engine writes (seal), or where the bits read gather and
/// turn back into the message (reveal).
///
/// [child] is the message as text. Sealing, a line sweeps it left to right
/// and leaves its bits behind, which then leave one by one for the carrier.
/// Revealing, bits arrive in order; then a line sweeps them back into the text.
class BitTape extends StatefulWidget {
  const BitTape({super.key, required this.bits, required this.mode, required this.p, required this.child, this.link, this.minHeight = 80});

  final List<int> bits;
  final BitDirection mode;
  final double p;
  final Widget child;
  final BitLink? link;
  final double minHeight;

  /// Size of one digit cell.
  static const cell = Size(12, 20);

  /// Where the text ends and the bits begin, 0–1 across the box.
  /// Sealing, the text is right of it; revealing, left of it.
  static double sweep(BitDirection mode, double p) =>
      mode == BitDirection.seal ? segment(p, BitTimeline.cipher.$1, BitTimeline.cipher.$2) : segment(p, BitTimeline.plain.$1, BitTimeline.plain.$2);

  /// The first bit shown: sealing, the next to leave; revealing, the oldest
  /// still in view once the box is full.
  static int first(BitDirection mode, double p, int count, int room) {
    if (mode == BitDirection.seal) return BitTimeline.sealClock(count).head(p).floor().clamp(0, count);
    return math.max(0, arrived(p, count) - room);
  }

  /// Bits that have landed in the box while revealing.
  static int arrived(double p, int count) => BitTimeline.liftClock(count).head(p - BitTimeline.span).floor().clamp(0, count);

  @override
  State<BitTape> createState() => _BitTapeState();
}

class _BitTapeState extends State<BitTape> {
  final _box = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.link?.attachSource(_source);
  }

  @override
  void didUpdateWidget(BitTape old) {
    super.didUpdateWidget(old);
    if (old.link != widget.link) {
      old.link?.detachSource(_source);
      widget.link?.attachSource(_source);
    }
  }

  @override
  void dispose() {
    widget.link?.detachSource(_source);
    super.dispose();
  }

  /// Global centre of the cell bit [i] leaves from (seal) or lands in (reveal).
  Offset? _source(int i) {
    final box = _box.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final g = TapeGrid(box.size);
    // Sealing, every bit leaves from the front of the tape. Revealing, bit i
    // lands at the end of what has arrived: slot i until the box is full,
    // then the last slot as the rest move up.
    final slot = widget.mode == BitDirection.seal ? 0 : math.min(i, g.room - 1);
    return box.localToGlobal(g.center(slot));
  }

  @override
  Widget build(BuildContext context) {
    final seal = widget.mode == BitDirection.seal;
    // No bits yet (no plan, nothing read): just the text.
    final x = widget.bits.isEmpty ? (seal ? 0.0 : 1.0) : BitTape.sweep(widget.mode, widget.p);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.minHeight),
      child: Stack(
        children: [
          // The text keeps the side the line has not reached (seal) or has passed (reveal).
          ClipRect(
            clipper: _Side(x, keepRight: seal),
            child: widget.child,
          ),
          Positioned.fill(
            child: CustomPaint(
              key: _box,
              painter: TapePainter(bits: widget.bits, mode: widget.mode, p: widget.p, sweep: x),
            ),
          ),
        ],
      ),
    );
  }
}

class _Side extends CustomClipper<Rect> {
  const _Side(this.x, {required this.keepRight});

  final double x;
  final bool keepRight;

  @override
  Rect getClip(Size size) =>
      keepRight ? Rect.fromLTRB(size.width * x, -8, size.width, size.height + 8) : Rect.fromLTRB(-8, -8, size.width * x, size.height + 8);

  @override
  bool shouldReclip(_Side old) => old.x != x || old.keepRight != keepRight;
}

/// Cells of digits in a box, row by row.
class TapeGrid {
  TapeGrid(this.size) : columns = math.max(1, (size.width / BitTape.cell.width).floor()), rows = math.max(1, (size.height / BitTape.cell.height).floor());

  final Size size;
  final int columns;
  final int rows;

  int get room => columns * rows;

  Offset center(int slot) => Offset((slot % columns + 0.5) * BitTape.cell.width, (slot ~/ columns + 0.5) * BitTape.cell.height);
}

/// The digits of a [BitTape] at one moment.
class TapePainter extends CustomPainter {
  TapePainter({required this.bits, required this.mode, required this.p, required this.sweep});

  final List<int> bits;
  final BitDirection mode;
  final double p;
  final double sweep;

  @override
  void paint(Canvas canvas, Size size) {
    if (bits.isEmpty || size.isEmpty) return;
    final g = TapeGrid(size);
    final seal = mode == BitDirection.seal;
    final line = size.width * sweep;
    final first = BitTape.first(mode, p, bits.length, g.room);
    final last = seal ? bits.length : BitTape.arrived(p, bits.length);
    for (var slot = 0; slot < g.room; slot++) {
      final i = first + slot;
      if (i >= last) break;
      final c = g.center(slot);
      // Bits live on the side the sweep has given them.
      if (seal ? c.dx > line : c.dx < line) continue;
      final a = seal
          ? 1.0
          : smooth(segment(p, BitTimeline.liftClock(bits.length).at(i) + BitTimeline.span * 0.8, BitTimeline.liftClock(bits.length).at(i) + BitTimeline.span));
      BitGlyphs.draw(canvas, c, bits[i], 3, BitGlyphs.color(bits[i]), (seal && slot == 0 ? 1 : 0.85) * a);
    }
    if (sweep > 0 && sweep < 1) {
      canvas.drawRect(Rect.fromLTWH(line - 1.5, -4, 3, size.height + 8), Paint()..color = PvColors.accentLight);
    }
  }

  @override
  bool shouldRepaint(TapePainter old) => old.p != p || old.bits != bits || old.mode != mode || old.sweep != sweep;
}
