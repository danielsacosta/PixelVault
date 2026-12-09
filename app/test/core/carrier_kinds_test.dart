import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/motion/carrier_view.dart';
import 'package:pixelvault/core/motion/film_painter.dart';
import 'package:pixelvault/core/motion/preparing_view.dart';
import 'package:pixelvault/core/motion/sound_painter.dart';
import 'package:pixelvault/core/motion/strokes.dart';

void _paint(CustomPainter painter, [Size size = const Size(320, 196)]) {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  recorder.endRecording().dispose();
}

const _moments = [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5), (0.0, 1.0)];

void main() {
  final levels = Uint8List.fromList(List.generate(40 * 16, (i) => (i * 37) % 256));

  test('sound painter draws every phase, with and without the clip\'s spectrogram', () {
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 50; i++) {
        final p = i / 50;
        for (final (working, finish) in _moments) {
          _paint(SoundPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish));
          _paint(SoundPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish, levels: levels, columns: 40, rows: 16));
        }
      }
    }
    // A spectrogram with fewer rows than the bands, and an empty canvas.
    _paint(SoundPainter(mode: CarrierMode.reveal, p: 0.1, t: 0, levels: Uint8List(8 * 4), columns: 8, rows: 4));
    _paint(SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 0), Size.zero);
  });

  test('sound: three voice bands, a pilot every fourth block, bits that go up or down', () {
    expect(SoundPainter.lanes, [(3, 5), (6, 7), (8, 9)]);
    expect([for (var c = 0; c < 9; c++) SoundPainter.isPilot(c)], [true, false, false, false, true, false, false, false, true]);
    final ups = [for (var c = 0; c < 200; c++) SoundPainter.bitUp(c, 4)];
    expect(ups.where((u) => u).length, inInclusiveRange(60, 140), reason: 'both kinds of bit show up');
  });

  test('film painter draws every phase', () {
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 50; i++) {
        final p = i / 50;
        for (final (working, finish) in _moments) {
          _paint(FilmPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish));
        }
      }
    }
    _paint(FilmPainter(mode: CarrierMode.seal, p: 0.5, t: 0), const Size(120, 60));
    _paint(FilmPainter(mode: CarrierMode.seal, p: 0.5, t: 0), Size.zero);
  });

  test('film: one frame in three carries bits; only the ones holding the message are key frames', () {
    expect([for (var i = 0; i < 13; i++) FilmPainter.isCarrier(i)], [for (var i = 0; i < 13; i++) i % 3 == 0]);
    expect([for (var i = 0; i < 13; i++) FilmPainter.holdsBits(i)], [for (var i = 0; i < 13; i++) i == 0 || i == 3 || i == 6]);
    expect(FilmPainter.isCarrier(-3), isFalse);
  });

  test('painters repaint only when something moved', () {
    final s = SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 1);
    expect(s.shouldRepaint(SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 1)), isFalse);
    expect(s.shouldRepaint(SoundPainter(mode: CarrierMode.seal, p: 0.6, t: 1)), isTrue);
    expect(s.shouldRepaint(SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 1, levels: levels, columns: 40, rows: 16)), isTrue);
    final f = FilmPainter(mode: CarrierMode.reveal, p: 0.5, t: 1);
    expect(f.shouldRepaint(FilmPainter(mode: CarrierMode.reveal, p: 0.5, t: 1)), isFalse);
    expect(f.shouldRepaint(FilmPainter(mode: CarrierMode.seal, p: 0.5, t: 1)), isTrue);
    final l = PreparingPainter(kind: CarrierKind.audio, t: 1);
    expect(l.shouldRepaint(PreparingPainter(kind: CarrierKind.audio, t: 1)), isFalse);
    expect(l.shouldRepaint(PreparingPainter(kind: CarrierKind.video, t: 1)), isTrue);
  });

  test('loader draws each format at any moment', () {
    for (final kind in CarrierKind.values) {
      for (var i = 0; i < 30; i++) {
        _paint(PreparingPainter(kind: kind, t: i * 0.37));
      }
      _paint(PreparingPainter(kind: kind, t: 1), Size.zero);
    }
  });

  test('strokes skip invisible marks and keep hashes in [0, 1)', () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const r = Rect.fromLTWH(0, 0, 20, 10);
    Strokes.veil(canvas, const Size(20, 10), 0);
    Strokes.fill(canvas, r, const Color(0xFFFFFFFF), 0);
    Strokes.frame(canvas, r, const Color(0xFFFFFFFF), 0);
    Strokes.dashed(canvas, r, const Color(0xFFFFFFFF), 0);
    Strokes.dashed(canvas, r, const Color(0xFFFFFFFF), 1);
    Strokes.bit(canvas, Offset.zero, 4, const Color(0xFFFFFFFF), 0);
    Strokes.scanRow(canvas, r, 5, 0);
    Strokes.scanColumn(canvas, r, 5, 0);
    recorder.endRecording().dispose();
    for (var k = 0; k < 100; k++) {
      expect(Strokes.hash(k), inInclusiveRange(0, 0.999999));
    }
  });

  testWidgets('carrier view plays the animation of its kind', (t) async {
    Future<CustomPainter?> painterFor(CarrierKind kind) async {
      await t.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 320,
            height: 196,
            child: CarrierView(photo: null, kind: kind, spectrum: SpectrumLevels(levels, 40, 16), mode: CarrierMode.seal, progress: 0.5, working: true),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 50));
      return t
          .widgetList<CustomPaint>(find.descendant(of: find.byType(CarrierView), matching: find.byType(CustomPaint)))
          .map((c) => c.painter)
          .whereType<CustomPainter>()
          .last;
    }

    expect(await painterFor(CarrierKind.photo), isA<CarrierPainter>());
    expect(await painterFor(CarrierKind.audio), isA<SoundPainter>().having((p) => p.columns, 'columns', 40));
    expect(await painterFor(CarrierKind.video), isA<FilmPainter>());
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('loader shows what is happening', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 320,
          height: 196,
          child: PreparingView(kind: CarrierKind.video, label: 'Leyendo el video'),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Leyendo el video'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });
}
