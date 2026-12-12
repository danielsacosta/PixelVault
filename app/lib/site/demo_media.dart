import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../core/motion/scene.dart';
import '../engine/engine_gateway.dart';
import 'png.dart';

/// The media of the landing's demos: a pixel-art landscape, a short film of it
/// and a spoken phrase, all made here in pure Dart (no files, no engine).
///
/// The bits come from a short message, scrambled the way a cipher leaves them
/// (uniform, no pattern). They are laid out with the engine's real geometry
/// ([DemoPlans]), so what the demo shows is where PixelVault writes.
abstract final class DemoMedia {
  static const message = 'Nos vemos a las 8.';

  /// Photo size: 40 × 30 blocks of 8 px.
  static const photoWidth = 320, photoHeight = 240;

  /// Film frame size: 20 × 12 blocks.
  static const frameWidth = 160, frameHeight = 96, filmFrames = 12;

  /// Bits the demos write (the message, framed and sealed, is about this long).
  static const sealedBits = 240;

  /// The sealed message: [sealedBits] uniform bits derived from [message].
  static List<int> bits([int count = sealedBits]) {
    var s = 0x9E3779B9;
    for (final b in utf8.encode(message)) {
      s = (s * 31 + b) & 0xFFFFFFFF; // stays exact on the web too
    }
    final out = <int>[];
    for (var i = 0; i < count; i++) {
      // xorshift32: the same stream on every platform.
      s ^= s << 13 & 0xFFFFFFFF;
      s ^= s >> 17;
      s ^= s << 5 & 0xFFFFFFFF;
      out.add(s >> 7 & 1);
    }
    return out;
  }

  static Uint8List? _photo;
  static List<Uint8List>? _frames;
  static AudioClip? _clip;

  /// The landscape at sunset, as a PNG.
  static Uint8List get photo => _photo ??= encodeRgbPng(photoWidth, photoHeight, landscape(photoWidth, photoHeight, 0));

  /// The same landscape as a short film: the sun sets and the sea moves.
  static List<Uint8List> get frames =>
      _frames ??= [for (var i = 0; i < filmFrames; i++) encodeRgbPng(frameWidth, frameHeight, landscape(frameWidth, frameHeight, i / filmFrames))];

  static CarrierScene photoScene() => CarrierScene(map: DemoPlans.blocks(photoWidth, photoHeight), written: bits(), width: photoWidth, height: photoHeight);

  static CarrierScene filmScene() => CarrierScene(
    map: const BlockMap(columns: frameWidth ~/ 8, rows: frameHeight ~/ 8, frames: [0, 3]),
    written: bits(),
    width: frameWidth,
    height: frameHeight,
    frames: frames,
  );

  static CarrierScene soundScene() => CarrierScene(map: DemoPlans.cells(sealedBits), written: bits(), clip: clip);

  /// A pixel-art landscape (sky, sun, mountains, sea) in the app's palette.
  /// [t] (0–1) moves time on: the sun goes down and the waves roll.
  static Uint8List landscape(int w, int h, double t) {
    final rgb = Uint8List(w * h * 3);
    final horizon = (h * 0.62).round();
    final sunX = w * 0.68, sunY = h * (0.34 + 0.12 * t), sunR = h * 0.13;
    final u = math.max(1, w ~/ 80); // one art pixel
    double ridge(double x, double f, double a, double o) => h * o + a * h * (math.sin(x * f) * 0.6 + math.sin(x * f * 2.7 + 1.3) * 0.4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        // Snap to art pixels so it reads as pixel art at any size.
        final ax = (x ~/ u * u).toDouble(), ay = (y ~/ u * u).toDouble();
        Color c;
        final dx = ax - sunX, dy = ay - sunY;
        if (ay < horizon) {
          final k = ay / horizon;
          c = Color.lerp(PvColors.accentDim, PvColors.sand, (k * 4).floor() / 4)!;
          if (dx * dx + dy * dy < sunR * sunR) c = PvColors.ink;
          if (ay > ridge(ax / w * 9, 1, 0.07, 0.42)) c = Color.lerp(PvColors.surface3, PvColors.accentDim, 0.35)!;
          if (ay > ridge(ax / w * 13 + 2, 1, 0.05, 0.53)) c = PvColors.surface2;
        } else {
          final k = (ay - horizon) / (h - horizon);
          c = Color.lerp(PvColors.accentDim, PvColors.surface1, (k * 3).floor() / 3)!;
          // The sun's glitter on the water, broken by the waves.
          final wave = math.sin(ax / w * 40 + ay * 0.9 - t * math.pi * 4);
          if ((ax - sunX).abs() < sunR * (1.2 - k) && wave > 0.2) c = Color.lerp(c, PvColors.sand, 0.7)!;
          if (wave > 0.93) c = Color.lerp(c, PvColors.accentLight, 0.35)!;
        }
        final i = (y * w + x) * 3;
        rgb[i] = (c.r * 255).round();
        rgb[i + 1] = (c.g * 255).round();
        rgb[i + 2] = (c.b * 255).round();
      }
    }
    return rgb;
  }

  /// "Nos vemos a las ocho", spoken: syllables of voice energy over 14 s.
  static AudioClip get clip => _clip ??= _speak();

  static AudioClip _speak() {
    const ms = 14000, bands = AudioClip.detailBands;
    final blocks = ms ~/ AudioClip.detailMs;
    double loud(double s) {
      // Syllables of ~260 ms with short gaps, phrases every ~2.4 s.
      final syllable = math.pow(math.max(0.0, math.sin(s * math.pi / 0.26)), 0.6).toDouble();
      final phrase = math.sin((s % 2.4) / 2.4 * math.pi);
      return syllable * (0.35 + 0.65 * phrase) * (s % 2.4 < 2.0 ? 1 : 0.1);
    }

    final detail = <int>[];
    for (var b = 0; b < blocks; b++) {
      final s = b * AudioClip.detailMs / 1000, v = loud(s);
      for (var band = 0; band < bands; band++) {
        // Voice lives in bands 3–11 (≈ 200–3 400 Hz), with two moving formants.
        final f1 = 4 + 1.5 * math.sin(s * 5.1), f2 = 8.5 + 1.5 * math.sin(s * 3.7 + 1);
        final formant = math.exp(-math.pow(band - f1, 2) / 2) + 0.8 * math.exp(-math.pow(band - f2, 2) / 3);
        final hiss = 0.08 + 0.04 * math.sin(band * 1.7 + b * 0.31);
        detail.add((255 * (v * formant * 0.9 + hiss).clamp(0, 1)).round());
      }
    }
    final wave = <int>[];
    for (var i = 0; i < ms ~/ AudioClip.waveMs; i++) {
      final s = i * AudioClip.waveMs / 1000;
      final a = 120 * loud(s) * (0.75 + 0.25 * math.sin(i * 1.9)) + 3;
      wave.addAll([(128 - a).round().clamp(0, 255), (128 + a * 0.92).round().clamp(0, 255)]);
    }
    const columns = 70;
    final spectrum = Uint8List(columns * bands);
    for (var c = 0; c < columns; c++) {
      final from = c * blocks ~/ columns;
      for (var r = 0; r < bands; r++) {
        spectrum[c * bands + r] = detail[from * bands + r];
      }
    }
    return AudioClip(rate: 16000, channels: 1, frames: ms * 16, durationMs: ms, spectrum: spectrum, columns: columns, rows: bands, detail: detail, wave: wave);
  }
}
