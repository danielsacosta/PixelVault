import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/motion/bit_stream.dart';
import 'package:pixelvault/core/motion/scene.dart';
import 'package:pixelvault/engine/engine_gateway.dart';

void _paint(CustomPainter painter, [Size size = const Size(320, 80)]) {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  recorder.endRecording().dispose();
}

List<int> _bits(int n) => [for (var i = 0; i < n; i++) (i * 7 + i ~/ 3) % 2];

void main() {
  test('the camera maps media to screen, covers a box and zooms evenly', () {
    const cam = Cam(2, 10, -4);
    expect(cam.apply(const Offset(3, 5)), const Offset(16, 6));
    expect(cam.rect(const Rect.fromLTWH(1, 1, 2, 3)), const Rect.fromLTWH(12, -2, 4, 6));
    final cover = Cam.cover(const Size(200, 100), 400, 400);
    expect((cover.scale, cover.dx, cover.dy), (0.5, 0, -50));
    // Halfway between ×1 and ×4 is ×2; the ends are the cameras themselves.
    expect(Cam.lerp(const Cam(1, 0, 0), const Cam(4, 0, 0), 0.5).scale, closeTo(2, 1e-9));
    expect(Cam.lerp(cam, cover, 0), cam);
    expect(Cam.lerp(cam, cover, 1), cover);
    expect(Cam.lerp(const Cam(1, 0, 0), const Cam(1, 8, 4), 0.5), const Cam(1, 4, 2));
    expect(cam == const Cam(2, 10, -4), isTrue);
    expect(cam.hashCode, const Cam(2, 10, -4).hashCode);
  });

  test('the bit clock is slow first, keeps the order, and inverts', () {
    final clock = BitTimeline.sealClock(1000);
    expect(clock.head(BitTimeline.write.$1), 0);
    expect(clock.head(BitTimeline.write.$2), closeTo(1000, 1e-6));
    expect(clock.head(0.3), lessThan(1000 * 0.3), reason: 'the first bits go slowly');
    for (final i in [0, 1, 10, 500, 999]) {
      expect(clock.head(clock.at(i)), closeTo(i.toDouble(), 1e-6));
    }
    expect([for (var i = 0; i < 50; i++) clock.at(i)], orderedEquals([for (var i = 0; i < 50; i++) clock.at(i)]..sort()));
    expect(BitClock(3, 0, 1).head(0.5), inInclusiveRange(1.0, 2.0));
  });

  test('flights leave in order, never more than asked, and land', () {
    final clock = BitTimeline.sealClock(4000);
    expect(flightsAt(clock, 0), isEmpty);
    expect(flightsAt(BitTimeline.sealClock(0), 0.5), isEmpty);
    final late = flightsAt(clock, 0.8, most: 50);
    expect(late.length, inInclusiveRange(1, 50));
    expect(late.every((f) => f.f >= 0 && f.f <= 1), isTrue);
    expect(late.map((f) => f.index), orderedEquals(late.map((f) => f.index).toList()..sort()));
  });

  test('stand-in plans have the engine\'s shape', () {
    final cells = DemoPlans.cells(72);
    expect(cells.length, 72);
    // Band by band inside a chunk, never on a pilot, inside the chunk.
    expect([for (var i = 0; i < 12; i++) cells.band(i)], everyElement(0));
    expect(cells.band(12), 1);
    for (var i = 0; i < 72; i++) {
      expect(cells.isPilot(cells.block(i)), isFalse);
      expect(cells.block(i) ~/ 16, i ~/ 36);
    }
    expect(cells.blocks, 32);
    final blocks = DemoPlans.blocks(64, 20);
    expect((blocks.columns, blocks.rows, blocks.perFrame), (8, 2, 16));
    const scene = CarrierScene(
      map: BlockMap(columns: 1, rows: 1, frames: [0]),
      written: [1],
    );
    expect(scene.exact, isTrue);
    expect(scene.withSize(8, 8).width, 8);
    expect(const CarrierScene().exact, isFalse);
  });

  test('digits draw as pixels and skip what cannot be seen', () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    BitGlyphs.draw(canvas, Offset.zero, 1, 3, BitGlyphs.color(1), 1);
    BitGlyphs.draw(canvas, Offset.zero, 0, 3, BitGlyphs.color(0), 1);
    BitGlyphs.draw(canvas, Offset.zero, 0, 0, BitGlyphs.color(0), 1);
    BitGlyphs.draw(canvas, Offset.zero, 0, 3, BitGlyphs.color(0), 0);
    recorder.endRecording().dispose();
    expect(BitGlyphs.color(1), isNot(BitGlyphs.color(0)));
  });

  test('the tape: text turns into bits, bits leave from the front, come back in order', () {
    expect(BitTape.sweep(BitDirection.seal, 0), 0);
    expect(BitTape.sweep(BitDirection.seal, BitTimeline.cipher.$2), 1);
    expect(BitTape.sweep(BitDirection.reveal, 0.5), 0);
    expect(BitTape.sweep(BitDirection.reveal, BitTimeline.plain.$2), 1);
    expect(BitTape.first(BitDirection.seal, 0, 100, 40), 0);
    expect(BitTape.first(BitDirection.seal, 1, 100, 40), 100);
    expect(BitTape.first(BitDirection.reveal, 0.1, 100, 40), 0);
    expect(BitTape.first(BitDirection.reveal, 1, 100, 40), 60);
    expect(BitTape.arrived(1, 100), 100);
    final g = TapeGrid(const Size(120, 60));
    expect((g.columns, g.rows, g.room), (10, 3, 30));
    expect(g.center(11), const Offset(18, 30));
    final bits = _bits(300);
    for (final mode in BitDirection.values) {
      for (var i = 0; i <= 20; i++) {
        final p = i / 20;
        _paint(TapePainter(bits: bits, mode: mode, p: p, sweep: BitTape.sweep(mode, p)));
      }
    }
    _paint(TapePainter(bits: const [], mode: BitDirection.seal, p: 0.5, sweep: 1));
    final a = TapePainter(bits: bits, mode: BitDirection.seal, p: 0.5, sweep: 1);
    expect(a.shouldRepaint(TapePainter(bits: bits, mode: BitDirection.seal, p: 0.5, sweep: 1)), isFalse);
    expect(a.shouldRepaint(TapePainter(bits: bits, mode: BitDirection.seal, p: 0.6, sweep: 1)), isTrue);
  });

  test('flight painter asks both ends and draws the bits between them', () {
    final link = BitLink();
    final bits = _bits(400);
    Offset? origin(Offset g) => g;
    // No ends yet: nothing to draw.
    _paint(FlightPainter(link: link, bits: bits, mode: BitDirection.seal, p: 0.5, origin: origin), const Size(300, 400));
    Offset? text(int i) => Offset(20, 300 + i % 3.0);
    Offset? carrier(int i) => Offset(10 + i % 40.0, 20);
    link
      ..attach(carrier)
      ..attachSource(text);
    expect(link.target(3), const Offset(13, 20));
    expect(link.source(4), const Offset(20, 301));
    for (final mode in BitDirection.values) {
      for (var i = 0; i <= 30; i++) {
        _paint(FlightPainter(link: link, bits: bits, mode: mode, p: i / 30, origin: origin), const Size(300, 400));
      }
    }
    _paint(FlightPainter(link: link, bits: bits, mode: BitDirection.seal, p: 0.5, origin: (_) => null), const Size(300, 400));
    _paint(FlightPainter(link: link, bits: const [], mode: BitDirection.seal, p: 0.5, origin: origin), const Size(300, 400));
    expect(FlightPainter.flights(400, BitDirection.reveal, 0.3), isNotEmpty);
    final f = FlightPainter(link: link, bits: bits, mode: BitDirection.seal, p: 0.5, origin: origin);
    expect(f.shouldRepaint(FlightPainter(link: link, bits: bits, mode: BitDirection.seal, p: 0.5, origin: origin)), isFalse);
    expect(f.shouldRepaint(FlightPainter(link: link, bits: bits, mode: BitDirection.reveal, p: 0.5, origin: origin)), isTrue);
    link
      ..detach(carrier)
      ..detachSource(text);
    expect(link.target(0), isNull);
    expect(link.source(0), isNull);
  });

  testWidgets('stage and tape: the tape tells where each bit is, the text gives way to the bits', (t) async {
    final link = BitLink();
    final bits = _bits(200);
    Future<void> show(BitDirection mode, double p, {List<int>? with_}) => t.pumpWidget(
      MaterialApp(
        home: Material(
          child: BitStage(
            link: link,
            bits: with_ ?? bits,
            mode: mode,
            p: p,
            child: Column(
              children: [
                const SizedBox(height: 200),
                SizedBox(
                  width: 240,
                  child: BitTape(bits: with_ ?? bits, mode: mode, p: p, link: link, child: const Text('hola')),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await show(BitDirection.seal, 0);
    expect(find.text('hola'), findsOneWidget);
    // Sealing, every bit leaves from the first cell of the tape.
    expect(link.source(0), link.source(150));
    await show(BitDirection.seal, 0.5);
    await show(BitDirection.reveal, 0.3);
    // Revealing, bits land one after another.
    expect(link.source(1)!.dx, greaterThan(link.source(0)!.dx));
    await show(BitDirection.reveal, 1);
    await show(BitDirection.seal, 0.5, with_: const []);
    expect(find.text('hola'), findsOneWidget);
    // A new link moves the tape's registration over.
    final other = BitLink();
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: BitTape(bits: bits, mode: BitDirection.seal, p: 0, link: other, child: const Text('hola')),
        ),
      ),
    );
    expect(other.source(0), isNotNull);
    await t.pumpWidget(const SizedBox());
    expect(other.source(0), isNull);
  });
}
