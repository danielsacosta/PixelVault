import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/motion/bit_stream.dart';
import 'package:pixelvault/core/motion/carrier_view.dart';
import 'package:pixelvault/core/motion/film_painter.dart';
import 'package:pixelvault/core/motion/scene.dart';
import 'package:pixelvault/core/motion/sound_painter.dart';
import 'package:pixelvault/engine/engine_gateway.dart';

const _size = Size(358, 196);

void _paint(CustomPainter painter, [Size size = _size]) {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  recorder.endRecording().dispose();
}

ui.Image _image(int w, int h) {
  final r = ui.PictureRecorder();
  Canvas(r).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFF336699));
  return r.endRecording().toImageSync(w, h);
}

List<int> _bits(int n) => [for (var i = 0; i < n; i++) (i * 5 + i ~/ 7) % 2];

const _moments = [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5)];

/// A clip of [ms] with a real-looking waveform and block spectrogram.
AudioClip _clip(int ms) => AudioClip(
  rate: 16000,
  channels: 1,
  frames: ms * 16,
  durationMs: ms,
  spectrum: Uint8List(64 * 16),
  columns: 64,
  rows: 16,
  detail: [for (var i = 0; i < ms ~/ 40 * 16; i++) (i * 37) % 256],
  wave: [
    for (var i = 0; i < ms ~/ 20; i++) ...[100 - i % 50, 150 + i % 60],
  ],
);

void main() {
  final photoScene = CarrierScene(
    map: const BlockMap(columns: 160, rows: 120, frames: [0]),
    written: _bits(900),
    width: 1280,
    height: 960,
  );
  final soundScene = CarrierScene(map: DemoPlans.cells(500), written: _bits(500), clip: _clip(120000));
  final filmScene = CarrierScene(
    map: const BlockMap(columns: 20, rows: 12, frames: [0, 3]),
    written: _bits(300),
    width: 160,
    height: 96,
    frames: [Uint8List(1)],
  );

  test('photo: bits go in the engine\'s blocks, row by row from the top left', () {
    // Once the bits are in, the camera shows the photo's full width from its top.
    final g = PhotoLayout.of(_size, photoScene, CarrierMode.seal, 0.96, 0);
    final side = _size.width / 160;
    expect(g.blockSide, closeTo(side, 1e-6));
    expect(g.bitCenter(0)!.dx, closeTo(side / 2, 1e-6));
    expect(g.bitCenter(161)!.dy - g.bitCenter(1)!.dy, closeTo(side, 1e-6), reason: 'bit 160 starts the second row');
    expect(g.bitCenter(900), isNull);
    expect(g.count, 900);
    // Before the hold it is the photo as shown (cover); early on it is close on block 0.
    expect(PhotoLayout.of(_size, photoScene, CarrierMode.seal, 0, 0).cam, Cam.cover(_size, 1280, 960));
    expect(PhotoLayout.of(_size, photoScene, CarrierMode.seal, 0.2, 0).blockSide, greaterThan(20));
    expect(PhotoLayout.of(_size, photoScene, CarrierMode.still, 0.5, 0).cam, Cam.cover(_size, 1280, 960));
    // No plan, no bits.
    expect(PhotoLayout.of(_size, const CarrierScene(), CarrierMode.seal, 0.5, 0).count, 0);
  });

  test('photo painter draws every phase, with the real photo or before it loads', () {
    final images = SceneImages(photo: _image(64, 48));
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 25; i++) {
        final p = i / 25;
        for (final (working, finish) in _moments) {
          _paint(CarrierPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish, scene: photoScene, images: images));
          _paint(CarrierPainter(mode: mode, p: p, t: p, working: working, finish: finish, scene: photoScene));
        }
      }
    }
    // A received photo a few pixels wider than its blocks keeps its real size.
    final odd = CarrierPainter(
      mode: CarrierMode.reveal,
      p: 0.1,
      t: 0,
      scene: photoScene.withSize(0, 0),
      images: SceneImages(photo: _image(1285, 963)),
    );
    expect(odd.layout(_size).width, 1285);
    final a = CarrierPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: photoScene);
    expect(a.shouldRepaint(CarrierPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: photoScene)), isFalse);
    expect(a.shouldRepaint(CarrierPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: photoScene, images: images)), isTrue);
  });

  test('sound: cells sit at their time block and their band\'s real frequencies', () {
    final g = SoundLayout.of(_size, soundScene, CarrierMode.seal, 0.5, 0);
    final map = soundScene.map! as CellMap;
    for (final i in [0, 1, 40, 200]) {
      final cell = g.cell(i);
      expect(cell.left, closeTo(g.x(map.block(i) * 120.0), 1e-6));
      final (lo, hi) = map.bands[map.band(i)];
      expect((cell.top, cell.bottom), (g.y(hi.toDouble()), g.y(lo.toDouble())));
    }
    // A 1 nudges its cell up, a 0 down.
    final one = soundScene.written!.indexOf(1), zero = soundScene.written!.indexOf(0);
    expect(g.cell(one, nudge: true).top, lessThan(g.cell(one).top));
    expect(g.cell(zero, nudge: true).top, greaterThan(g.cell(zero).top));
    // Higher is higher up; the axis is the preview's.
    expect(g.y(2000), lessThan(g.y(500)));
    expect(g.y(60), closeTo(g.spectrum.bottom, 1e-6));
    expect(g.y(20000), closeTo(g.y(9600), 1e-6));
    expect(g.bitCenter(-1), isNull);
    // The window: the whole clip at rest, close on the first chunks early on.
    expect(SoundLayout.of(_size, soundScene, CarrierMode.still, 0, 0).window, 120000);
    expect(SoundLayout.of(_size, soundScene, CarrierMode.seal, 0.15, 0).window, lessThan(10000));
  });

  test('sound painter draws every phase, with the clip\'s detail or only its spectrum', () {
    final bare = CarrierScene(map: soundScene.map, written: soundScene.written);
    final levels = Uint8List.fromList(List.generate(40 * 16, (i) => i % 256));
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 25; i++) {
        final p = i / 25;
        for (final (working, finish) in _moments) {
          _paint(SoundPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish, scene: soundScene));
          _paint(SoundPainter(mode: mode, p: p, t: p, working: working, finish: finish, scene: bare, levels: levels, columns: 40, rows: 16));
        }
      }
    }
    final a = SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: soundScene);
    expect(a.shouldRepaint(SoundPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: bare)), isTrue);
  });

  test('film: bits go in the carrier frames\' blocks, one frame after the other', () {
    final g = FilmLayout.of(_size, filmScene, CarrierMode.seal, 0.92, 0, 0, 0);
    final first = g.frame(0), second = g.frame(3);
    expect(first.contains(g.blockAtRest(0).center), isTrue);
    expect(g.blockAtRest(0).topLeft, first.topLeft);
    expect(g.blockAtRest(20).top, closeTo(first.top + first.height / 12, 1e-6), reason: 'block 20 starts row 2');
    expect(second.contains(g.blockAtRest(240).center), isTrue, reason: 'bit 240 is the first of frame 3');
    expect(g.bitCenter(300), isNull);
    // The strip only runs as far as the frames it has.
    expect(FilmLayout.of(_size, filmScene, CarrierMode.seal, 1, 0, 100, 1).roll, 3);
  });

  test('film painter draws every phase, with real frames or none', () {
    final images = SceneImages(photo: _image(160, 96), frames: [_image(40, 24), _image(40, 24)]);
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 25; i++) {
        final p = i / 25;
        for (final (working, finish) in _moments) {
          _paint(FilmPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish, scene: filmScene, images: images));
          _paint(FilmPainter(mode: mode, p: p, t: p, working: working, finish: finish, scene: filmScene));
        }
      }
    }
    final a = FilmPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: filmScene);
    expect(a.shouldRepaint(FilmPainter(mode: CarrierMode.seal, p: 0.5, t: 1, scene: filmScene, images: images)), isTrue);
  });

  testWidgets('carrier view tells the stage where each bit is, for every kind', (t) async {
    final link = BitLink();
    for (final (kind, scene) in [(CarrierKind.photo, photoScene), (CarrierKind.audio, soundScene), (CarrierKind.video, filmScene)]) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: _size.width,
              height: _size.height,
              child: CarrierView(photo: null, kind: kind, mode: CarrierMode.seal, progress: 0.5, scene: scene, link: link),
            ),
          ),
        ),
      );
      expect(link.target(0), isNotNull, reason: '$kind');
    }
    // Moving to another link takes the registration along; leaving drops it.
    final other = BitLink();
    await t.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 100,
          height: 100,
          child: CarrierView(photo: null, mode: CarrierMode.seal, progress: 0.5, scene: photoScene, link: other),
        ),
      ),
    );
    expect(link.target(0), isNull);
    expect(other.target(0), isNotNull);
    await t.pumpWidget(const SizedBox());
    expect(other.target(0), isNull);
  });

  testWidgets('carrier view decodes the photo and the film strip it is given', (t) async {
    final png = await t.runAsync(() async {
      final image = _image(16, 16);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    // The decoding is real work, so the widget starts outside the fake clock.
    await t.runAsync(() async {
      await t.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 160,
            height: 96,
            child: CarrierView(
              photo: png,
              kind: CarrierKind.video,
              mode: CarrierMode.seal,
              progress: 0.3,
              scene: CarrierScene(
                map: filmScene.map,
                written: filmScene.written,
                width: 160,
                height: 96,
                frames: [
                  png!,
                  Uint8List.fromList([1, 2, 3]),
                ],
              ),
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    final painter = t.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<FilmPainter>().last;
    expect(painter.images.photo, isNotNull);
    expect(painter.images.frames, hasLength(1), reason: 'a file that is not an image is skipped');
    await t.pumpWidget(const SizedBox());
  });
}
