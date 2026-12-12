import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/site/png.dart';

void main() {
  test('checksums match their standard check values', () {
    expect(crc32(ascii.encode('123456789')), 0xCBF43926);
    expect(adler32(ascii.encode('Wikipedia')), 0x11E60398);
  });

  test('stored zlib streams inflate back, across several blocks', () {
    for (final n in [0, 1, 65535, 65536, 150000]) {
      final data = Uint8List.fromList(List.generate(n, (i) => i * 7 % 251));
      expect(ZLibDecoder().convert(zlibStored(data)), data, reason: '$n bytes');
    }
  });

  testWidgets('the PNG decodes to the same pixels', (t) async {
    const w = 5, h = 3;
    final rgb = Uint8List.fromList(List.generate(w * h * 3, (i) => i * 17 % 256));
    final png = encodeRgbPng(w, h, rgb);
    final pixels = await t.runAsync(() async {
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (w, h));
      return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    });
    for (var i = 0; i < w * h; i++) {
      expect(pixels!.sublist(i * 4, i * 4 + 3), rgb.sublist(i * 3, i * 3 + 3), reason: 'pixel $i');
      expect(pixels[i * 4 + 3], 255);
    }
  });
}
