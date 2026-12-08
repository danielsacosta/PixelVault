import 'dart:math' as math;
import 'dart:typed_data';

/// A procedural, music-like WAV (16-bit PCM, mono): a few chords with soft
/// noise on top, so every band the audio carrier uses has energy.
/// Deterministic, so E2E runs are reproducible.
Uint8List song({int seconds = 30, int rate = 44100, int seed = 1}) {
  final n = seconds * rate;
  final data = ByteData(44 + n * 2);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + n * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, n * 2, Endian.little);

  const chords = [
    [220.0, 277.2, 329.6],
    [196.0, 246.9, 293.7],
    [174.6, 220.0, 261.6],
    [164.8, 207.7, 246.9],
  ];
  var s = seed * 7919 + 13;
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    final chord = chords[(t / 2).floor() % chords.length];
    var v = 0.0;
    for (final f in chord) {
      for (var h = 1; h <= 6; h++) {
        v += math.sin(2 * math.pi * f * h * t) / (h * 1.5);
      }
    }
    s = (s * 1103515245 + 12345) & 0x7fffffff;
    final noise = ((s >> 8) % 2000 - 1000) / 1000;
    final beat = 0.6 + 0.4 * math.pow(math.cos(math.pi * t * 2), 2);
    data.setInt16(44 + i * 2, ((v * 0.09 * beat + noise * 0.05) * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  return data.buffer.asUint8List();
}
