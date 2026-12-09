import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'carrier_view.dart';
import 'motion.dart';
import 'strokes.dart';

/// Shown in the frame while a picked file is opened and prepared: a photo
/// develops block by block, a sound's levels dance under a playhead, or a
/// film strip rolls through its gate. It loops for as long as the work takes
/// (there is no fake percentage), with a short line saying what is happening.
class PreparingView extends StatefulWidget {
  const PreparingView({super.key, required this.kind, required this.label});

  final CarrierKind kind;

  /// What is happening, in a few words ("Preparando la foto").
  final String label;

  @override
  State<PreparingView> createState() => _PreparingViewState();
}

class _PreparingViewState extends State<PreparingView> with SingleTickerProviderStateMixin {
  late final Ticker _clock = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6));
  double _t = 0;

  @override
  void initState() {
    super.initState();
    // Never in test mode: frames must settle there.
    if (PvMotion.ambient) _clock.start();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: PreparingPainter(kind: widget.kind, t: _t),
        ),
      ),
      Align(
        alignment: Alignment.bottomLeft,
        child: Container(
          margin: const EdgeInsets.all(PvSpace.s),
          padding: const EdgeInsets.symmetric(horizontal: PvSpace.m, vertical: PvSpace.xs + 2),
          color: PvColors.bg,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.label, style: PvType.label),
              const SizedBox(width: PvSpace.s),
              CustomPaint(size: const Size(22, 6), painter: _Dots(_t)),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Three pixel dots that light up in turn.
class _Dots extends CustomPainter {
  const _Dots(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final on = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 6 - i * 1.2));
      Strokes.fill(canvas, Rect.fromLTWH(i * 8.0, 0, 7, 7), PvColors.accentLight, on);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.t != t;
}

/// One frame of the loader. Public so tests can paint any moment.
class PreparingPainter extends CustomPainter {
  PreparingPainter({required this.kind, required this.t});

  final CarrierKind kind;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = PvColors.surface1);
    switch (kind) {
      case CarrierKind.photo:
        _develop(canvas, size);
      case CarrierKind.audio:
        _levels(canvas, size);
      case CarrierKind.video:
        _reel(canvas, size);
    }
    canvas.restore();
  }

  /// A photo developing: blocks light up in a diagonal wave under a scan line.
  void _develop(Canvas canvas, Size size) {
    const cols = 16;
    final cell = size.width / cols;
    final rows = (size.height / cell).ceil();
    final wave = (t * 0.45) % 1.0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final d = (c + r) / (cols + rows);
        final phase = (wave - d) % 1.0;
        final glow = math.max(0.0, 1 - phase / 0.35);
        final rest = 0.08 + 0.10 * Strokes.hash(r * cols + c);
        final rect = Rect.fromLTWH(c * cell, r * cell, cell, cell);
        Strokes.fill(canvas, rect, glow > 0.6 ? PvColors.accentLight : PvColors.accent, rest + 0.55 * glow);
      }
    }
    Strokes.scanRow(canvas, Offset.zero & size, ((t * 0.6) % 1.0) * size.height, 0.8);
  }

  /// A sound's levels: columns of blocks rise and fall under a playhead.
  void _levels(Canvas canvas, Size size) {
    const cols = 24, rows = 12;
    final w = size.width / cols, h = size.height / rows;
    final head = (t * 0.35) % 1.0 * size.width;
    for (var c = 0; c < cols; c++) {
      final x = (c + 0.5) * w;
      final near = math.max(0.0, 1 - (x - head).abs() / (w * 4));
      final level = 0.25 + 0.25 * math.sin(t * 3.1 + c * 0.7) + 0.2 * math.sin(t * 5.3 + c * 1.9) + 0.3 * near;
      final height = (clamp01(level) * rows).ceil();
      for (var r = 0; r < height; r++) {
        final rect = Rect.fromLTWH(c * w, size.height - (r + 1) * h, w, h);
        Strokes.fill(canvas, rect, r == height - 1 ? PvColors.accentLight : PvColors.accent, 0.35 + 0.45 * near + 0.2 * (r / rows));
      }
    }
    Strokes.scanColumn(canvas, Offset.zero & size, head, 0.9);
  }

  /// A film strip rolling through a gate.
  void _reel(Canvas canvas, Size size) {
    final band = math.max(14.0, size.height * 0.12);
    final frameW = size.width / 2.6;
    final roll = t * 0.8;
    final bandPaint = Paint()..color = PvColors.bg;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, band), bandPaint);
    canvas.drawRect(Rect.fromLTWH(0, size.height - band, size.width, band), bandPaint);
    final hole = band * 0.42, pitch = frameW / 4;
    final shift = (roll * frameW) % pitch;
    for (var x = -shift; x < size.width + pitch; x += pitch) {
      for (final y in [(band - hole) / 2, size.height - (band + hole) / 2]) {
        Strokes.fill(canvas, Rect.fromLTWH(x + (pitch - hole) / 2, y, hole + 2, hole + 2), PvColors.surface3, 1);
      }
    }
    final top = band + 4, height = size.height - 2 * band - 8;
    final first = roll.floor() - 2;
    for (var i = first; i <= first + 5; i++) {
      final left = size.width / 2 + (i - roll - 0.5) * frameW + 4;
      final rect = Rect.fromLTWH(left, top, frameW - 8, height);
      if (rect.right < 0 || rect.left > size.width) continue;
      // Each frame is a little grid of blocks that shimmers.
      const gc = 6, gr = 4;
      for (var k = 0; k < gc * gr; k++) {
        final b = Rect.fromLTWH(rect.left + (k % gc) * rect.width / gc, rect.top + (k ~/ gc) * rect.height / gr, rect.width / gc, rect.height / gr);
        final a = 0.10 + 0.25 * (0.5 + 0.5 * math.sin(t * 2 + k * 0.9 + i * 2.3));
        Strokes.fill(canvas, b, i % 3 == 0 ? PvColors.accent : PvColors.accentDim, a);
      }
      canvas.drawRect(Rect.fromLTWH(rect.left - 6, top, 4, height), bandPaint);
    }
    // The gate in the middle.
    final gate = Rect.fromLTWH((size.width - frameW) / 2 + 1, top - 3, frameW - 2, height + 6);
    final arm = math.min(gate.width, gate.height) * 0.18;
    final ink = Paint()..color = PvColors.ink;
    for (final (corner, dx, dy) in [(gate.topLeft, 1.0, 1.0), (gate.topRight, -1.0, 1.0), (gate.bottomLeft, 1.0, -1.0), (gate.bottomRight, -1.0, -1.0)]) {
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(arm * dx, 3 * dy)), ink);
      canvas.drawRect(Rect.fromPoints(corner, corner + Offset(3 * dx, arm * dy)), ink);
    }
  }

  @override
  bool shouldRepaint(PreparingPainter old) => old.t != t || old.kind != kind;
}
