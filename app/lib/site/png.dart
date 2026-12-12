import 'dart:convert';
import 'dart:typed_data';

/// Smallest possible PNG writer, so the landing can make its demo pictures in
/// pure Dart on any platform (no `dart:io`, no asset in the app).
///
/// [rgb] is [width] × [height] pixels, 3 bytes each, row by row. The image
/// data goes in stored (uncompressed) deflate blocks: the pictures are small.
Uint8List encodeRgbPng(int width, int height, Uint8List rgb) {
  assert(rgb.length == width * height * 3);
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filter: none
    raw.add(Uint8List.sublistView(rgb, y * width * 3, (y + 1) * width * 3));
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2); // colour type: RGB
  return (BytesBuilder()
        ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', zlibStored(raw.takeBytes())))
        ..add(_chunk('IEND', Uint8List(0))))
      .takeBytes();
}

/// A zlib stream holding [data] in stored blocks of at most 65 535 bytes.
Uint8List zlibStored(Uint8List data) {
  final out = BytesBuilder()..add(const [0x78, 0x01]);
  var at = 0;
  do {
    final n = (data.length - at).clamp(0, 0xFFFF);
    final last = at + n >= data.length;
    out
      ..addByte(last ? 1 : 0)
      ..add([n & 0xFF, n >> 8, ~n & 0xFF, (~n >> 8) & 0xFF])
      ..add(Uint8List.sublistView(data, at, at + n));
    at += n;
  } while (at < data.length);
  final a = adler32(data);
  return (out..add([a >> 24 & 0xFF, a >> 16 & 0xFF, a >> 8 & 0xFF, a & 0xFF])).takeBytes();
}

int adler32(List<int> data) {
  var a = 1, b = 0;
  for (final x in data) {
    a = (a + x) % 65521;
    b = (b + a) % 65521;
  }
  return b << 16 | a;
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final x in data) {
    c = _crcTable[(c ^ x) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

Uint8List _chunk(String type, Uint8List body) {
  final head = ascii.encode(type);
  final size = ByteData(4)..setUint32(0, body.length);
  final crc = ByteData(4)..setUint32(0, crc32([...head, ...body]));
  return (BytesBuilder()
        ..add(size.buffer.asUint8List())
        ..add(head)
        ..add(body)
        ..add(crc.buffer.asUint8List()))
      .takeBytes();
}
