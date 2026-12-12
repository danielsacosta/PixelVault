import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/core/motion/carrier_view.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/site/demo_media.dart';
import 'package:pixelvault/site/demo_stage.dart';

void main() {
  test('the sealed bits are the same every time and look like a cipher', () {
    final bits = DemoMedia.bits();
    expect(bits, DemoMedia.bits());
    expect(bits, hasLength(DemoMedia.sealedBits));
    expect(bits.every((b) => b == 0 || b == 1), isTrue);
    final ones = bits.where((b) => b == 1).length;
    expect(ones, inInclusiveRange(90, 150));
  });

  test('every bit has a place in its carrier, with the engine\'s geometry', () {
    final photo = DemoMedia.photoScene().map! as BlockMap;
    expect((photo.columns, photo.rows), (40, 30));
    expect(DemoMedia.sealedBits, lessThan(photo.columns * photo.rows));
    final film = DemoMedia.filmScene();
    final blocks = film.map! as BlockMap;
    expect(blocks.columns * blocks.rows * blocks.frames.length, greaterThanOrEqualTo(DemoMedia.sealedBits));
    expect(film.frames, hasLength(DemoMedia.filmFrames));
    final sound = DemoMedia.soundScene();
    final cells = sound.map! as CellMap;
    expect(cells.length, DemoMedia.sealedBits);
    expect(cells.block(cells.length - 1) * cells.blockMs, lessThan(sound.clip!.durationMs));
  });

  test('the spoken phrase has a waveform and a spectrogram of the right size', () {
    final clip = DemoMedia.clip;
    expect(clip.detailBlocks, clip.durationMs ~/ AudioClip.detailMs);
    expect(clip.wavePairs, clip.durationMs ~/ AudioClip.waveMs);
    expect(clip.spectrum.length, clip.columns * clip.rows);
    for (var i = 0; i < clip.wavePairs; i++) {
      expect(clip.wave[2 * i], lessThanOrEqualTo(128));
      expect(clip.wave[2 * i + 1], greaterThanOrEqualTo(128));
    }
    // Voice, then silence between phrases.
    final loudest = clip.wave.reduce((a, b) => a > b ? a : b);
    expect(loudest, greaterThan(200));
  });

  test('the film moves on: no two first frames are the same', () {
    final a = DemoMedia.landscape(40, 24, 0), b = DemoMedia.landscape(40, 24, 0.5);
    expect(a, hasLength(40 * 24 * 3));
    expect(a, isNot(b));
  });

  testWidgets('the photo is a real PNG of its size', (t) async {
    final size = await t.runAsync(() async {
      final image = (await (await ui.instantiateImageCodec(DemoMedia.photo)).getNextFrame()).image;
      return (image.width, image.height);
    });
    expect(size, (DemoMedia.photoWidth, DemoMedia.photoHeight));
  });

  test('the loop writes, rests, reads and rests, and says so', () {
    expect(DemoBeat.at(0).sealing, isTrue);
    expect(DemoBeat.at(0.21).p, closeTo(0.5, 1e-9));
    expect(DemoBeat.at(0.45).done, isTrue);
    expect(DemoBeat.at(0.5).sealing, isFalse);
    expect(DemoBeat.at(0.95).done, isTrue);
    expect(DemoBeat.at(0).caption(240), 'Escribiendo el bit 1 de 240.');
    expect(DemoBeat.at(0.45).caption(240), 'Los 240 bits están dentro.');
    expect(DemoBeat.at(0.5).caption(240), 'Leyendo el bit 1 de 240.');
    expect(DemoBeat.at(0.95).caption(240), 'Los 240 bits salieron: el mensaje está de vuelta.');
    expect(CarrierKind.values, hasLength(3));
  });
}
