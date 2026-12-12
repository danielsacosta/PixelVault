import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../core/motion/motion.dart';

/// Scroll-linked motion for the landing, the way bloqui.github.io and the
/// portfolio do it in CSS: things rise in as they enter, words light up as
/// you read, cards stack as you pass them. Only opacity and transforms move.

/// The page's scroll, for every effect below it.
class SiteScroll extends InheritedWidget {
  const SiteScroll({super.key, required this.controller, required this.top, required super.child});

  final ScrollController controller;

  /// What the fixed header covers at the top of the window.
  final double top;

  static SiteScroll? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SiteScroll>();

  @override
  bool updateShouldNotify(SiteScroll old) => old.controller != controller || old.top != top;
}

/// How far a box is through the window.
enum ScrollSpan {
  /// 0 as it peeks in at the bottom, 1 as it leaves at the top.
  view,

  /// 0 with its top at the top of the window, 1 once it has left.
  exit,

  /// 0 when its top crosses [start] (a fraction of the window), 1 at [end].
  focus,
}

double scrollProgress(ScrollSpan span, {required double top, required double height, required double window, double start = 0.9, double end = 0.3}) {
  final p = switch (span) {
    ScrollSpan.exit => -top / math.max(1, height),
    ScrollSpan.focus => (start * window - top) / math.max(1, (start - end) * window),
    ScrollSpan.view => (window - top) / math.max(1, window + height),
  };
  return clamp01(p);
}

/// The eased curve every entrance uses (cubic-bezier(.2, .7, .2, 1)).
const Curve siteEase = Cubic(0.2, 0.7, 0.2, 1);

/// Calls [onScroll] with this widget's box (window coordinates) on every
/// scroll and after every layout.
mixin _Tracks<T extends StatefulWidget> on State<T> {
  ScrollController? _controller;

  void onBox(Rect box, double window);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = SiteScroll.maybeOf(context)?.controller;
    if (c != _controller) {
      _controller?.removeListener(_measure);
      _controller = c?..addListener(_measure);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _controller?.removeListener(_measure);
    super.dispose();
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    onBox(box.localToGlobal(Offset.zero) & box.size, MediaQuery.sizeOf(context).height);
  }
}

/// Builds its child with the scroll progress [p] of its own box.
class ScrollFx extends StatefulWidget {
  const ScrollFx({super.key, this.span = ScrollSpan.view, this.start = 0.9, this.end = 0.3, this.initial = 0, required this.builder, this.child});

  final ScrollSpan span;
  final double start;
  final double end;

  /// Progress before the first measure.
  final double initial;
  final Widget Function(BuildContext context, double p, Widget? child) builder;
  final Widget? child;

  @override
  State<ScrollFx> createState() => _ScrollFxState();
}

class _ScrollFxState extends State<ScrollFx> with _Tracks {
  late double _p = widget.initial;

  @override
  void onBox(Rect box, double window) {
    final p = scrollProgress(widget.span, top: box.top, height: box.height, window: window, start: widget.start, end: widget.end);
    if ((p - _p).abs() > 1e-4) setState(() => _p = p);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, MediaQuery.disableAnimationsOf(context) ? widget.initial : _p, widget.child);
}

/// Rises and fades in once, the first time it comes into view (on load if it
/// already is). [delay] staggers siblings.
class Reveal extends StatefulWidget {
  const Reveal({super.key, this.delay = Duration.zero, this.rise = 28, required this.child});

  final Duration delay;
  final double rise;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin, _Tracks {
  // The delay is the start of the same animation, so nothing is left waiting
  // when the widget goes away.
  late final _total = (widget.delay.inMilliseconds + 900) / PvMotion.speed;
  late final _in = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _total.round()),
  );
  late final _from = widget.delay.inMilliseconds / PvMotion.speed / _total;
  var _started = false;

  @override
  void onBox(Rect box, double window) {
    if (_started || box.top > window * 0.92 || box.bottom < 0) return;
    _started = true;
    _in.forward();
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _in,
      child: widget.child,
      builder: (context, child) {
        final t = siteEase.transform(Interval(_from, 1).transform(_in.value));
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, widget.rise * (1 - t)), child: child),
        );
      },
    );
  }
}

/// How lit word [i] of [n] is at scroll progress [p]: they light up one after
/// another, and the unlit ones stay faintly readable.
double wordLight(double p, int i, int n) => (p * (n + 3) - i).clamp(0.16, 1.0);

/// A paragraph whose words light up as it crosses the window.
class ScrubText extends StatelessWidget {
  const ScrubText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final words = text.split(' ');
    return ScrollFx(
      span: ScrollSpan.focus,
      start: 0.92,
      end: 0.25,
      initial: 1,
      builder: (context, p, _) => Text.rich(
        TextSpan(
          children: [
            for (final (i, w) in words.indexed)
              TextSpan(
                text: i < words.length - 1 ? '$w ' : w,
                style: style.copyWith(color: style.color!.withValues(alpha: wordLight(p, i, words.length))),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where each of a stack of cards is while you scroll past it: each one pins
/// a little lower than the one before, and shrinks and dims as the next one
/// covers it.
class StackGeometry {
  StackGeometry({required this.count, required this.card, required this.gap, required this.pin, required this.step, required this.offset})
    : height = count * card + (count - 1) * gap;

  final int count;
  final double card;
  final double gap;

  /// Where the first card pins, from the top of the window.
  final double pin;

  /// How much lower each next card pins.
  final double step;

  /// Window top of the stack.
  final double offset;

  /// Height the stack takes in the page.
  final double height;

  double natural(int i) => i * (card + gap);

  /// Top of card [i], inside the stack.
  double top(int i) => (pin + i * step - offset).clamp(natural(i), height - card);

  /// How much card [i] is covered by the next one (0–1).
  double covered(int i) => i >= count - 1 ? 0 : clamp01((top(i) + card - top(i + 1)) / card);
}

/// Cards that stack as you scroll, like `[data-stack]` on bloqui.github.io.
class CardStack extends StatefulWidget {
  const CardStack({super.key, required this.card, this.gap = PvSpace.l, this.step = 14, required this.children});

  final double card;
  final double gap;
  final double step;
  final List<Widget> children;

  @override
  State<CardStack> createState() => _CardStackState();
}

class _CardStackState extends State<CardStack> with _Tracks {
  double _offset = double.infinity;

  @override
  void onBox(Rect box, double window) {
    if ((box.top - _offset).abs() > 0.1) setState(() => _offset = box.top);
  }

  @override
  Widget build(BuildContext context) {
    final pin = (SiteScroll.maybeOf(context)?.top ?? 0) + PvSpace.l;
    // On a short window (a phone on its side) they just follow each other.
    final still = MediaQuery.sizeOf(context).height < 560 || MediaQuery.disableAnimationsOf(context);
    final g = StackGeometry(
      count: widget.children.length,
      card: widget.card,
      gap: widget.gap,
      pin: pin,
      step: widget.step,
      offset: still ? double.infinity : _offset,
    );
    return SizedBox(
      height: g.height,
      child: Stack(
        children: [
          for (final (i, child) in widget.children.indexed)
            Positioned(
              top: g.top(i),
              left: 0,
              right: 0,
              height: widget.card,
              child: Transform.scale(
                scale: 1 - g.covered(i) * 0.07,
                alignment: Alignment.topCenter,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    IgnorePointer(
                      child: ColoredBox(color: PvColors.bg.withValues(alpha: g.covered(i) * 0.45)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Concentric pixel discs that breathe, the landing's halo.
class PixelRings extends StatefulWidget {
  const PixelRings({super.key, required this.radii, this.color = PvColors.accent, this.unit = 8, this.scale = 1});

  final List<double> radii;
  final Color color;
  final double unit;
  final double scale;

  @override
  State<PixelRings> createState() => _PixelRingsState();
}

class _PixelRingsState extends State<PixelRings> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void initState() {
    super.initState();
    if (PvMotion.ambient) _breath.repeat();
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _breath,
      builder: (context, _) => CustomPaint(
        painter: PixelRingsPainter(radii: widget.radii, color: widget.color, unit: widget.unit, t: _breath.value, scale: widget.scale),
      ),
    ),
  );
}

class PixelRingsPainter extends CustomPainter {
  PixelRingsPainter({required this.radii, required this.color, required this.unit, required this.t, this.scale = 1});

  final List<double> radii;
  final Color color;
  final double unit;
  final double t;
  final double scale;

  /// A disc drawn in whole pixels of [unit], one rectangle per row.
  static Path disc(double r, double unit) {
    final path = Path();
    final rows = (r / unit).floor();
    for (var y = -rows; y < rows; y++) {
      final mid = (y + 0.5) * unit;
      final half = (math.sqrt(math.max(0, r * r - mid * mid)) / unit).round() * unit;
      if (half > 0) path.addRect(Rect.fromLTRB(-half, y * unit, half, (y + 1) * unit));
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // Outer rings are fainter; each breathes a little after the one inside it.
    final rings = [...radii]..sort();
    for (var i = rings.length - 1; i >= 0; i--) {
      final r = rings[i], k = 1 - i / rings.length;
      final breath = 1 + 0.05 * math.sin(2 * math.pi * (t - i * 0.12));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.drawPath(disc(r * breath * scale, unit), Paint()..color = color.withValues(alpha: 0.08 + 0.3 * k * k));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(PixelRingsPainter old) => old.t != t || old.scale != scale || old.radii != radii || old.color != color;
}

/// Runs its child's animations only while it is on screen (or near it).
class WhenVisible extends StatefulWidget {
  const WhenVisible({super.key, required this.child});

  final Widget child;

  @override
  State<WhenVisible> createState() => _WhenVisibleState();
}

class _WhenVisibleState extends State<WhenVisible> with _Tracks {
  var _on = true;

  @override
  void onBox(Rect box, double window) {
    final on = box.bottom > -window * 0.25 && box.top < window * 1.25;
    if (on != _on) setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) => TickerMode(enabled: _on, child: widget.child);
}
