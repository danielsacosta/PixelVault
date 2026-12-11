import 'dart:typed_data';

import '../engine/engine_gateway.dart';

/// The same questions for every kind of file: what lock it has, open it,
/// what survives each app, and a picture to show while it works. Hide,
/// Inbox and Reveal ask through here so none of them branches on formats.
extension Carriers on EngineGateway {
  Future<Inspection> inspectFile(MediaFormat format, Uint8List file) async => switch (format) {
    MediaFormat.image => inspectImage(await decodeImage(file)),
    MediaFormat.audio => inspectAudio(file),
    MediaFormat.video => inspectVideo(file),
  };

  Future<RevealData> revealFile(MediaFormat format, Uint8List file, Unlock unlock) async => switch (format) {
    MediaFormat.image => revealImage(await decodeImage(file), unlock),
    MediaFormat.audio => revealAudio(file, unlock),
    MediaFormat.video => revealVideo(file, unlock),
  };

  Future<List<ChannelSurvival>> survivalOfFile(MediaFormat format, Uint8List sealed) async => switch (format) {
    MediaFormat.image => survival(await decodeImage(sealed)),
    MediaFormat.audio => audioSurvival(sealed),
    MediaFormat.video => videoSurvival(sealed),
  };

  /// What the carrier view shows: the photo itself, a video's first frame,
  /// or, for audio, its spectrogram (returned apart, the screen draws it).
  Future<Picture> pictureOf(MediaFormat format, Uint8List file) async => switch (format) {
    MediaFormat.image => Picture(photo: file),
    MediaFormat.audio => Picture(clip: await audioInfo(file)),
    MediaFormat.video => await _film(file),
  };

  Future<Picture> _film(Uint8List file) async {
    final v = await videoInfo(file);
    return Picture(photo: await encodePng(v.poster), frames: [for (final f in v.strip) await encodePng(f)], width: v.width, height: v.height);
  }
}

/// An encoded image to show, or an audio clip whose spectrogram is drawn.
class Picture {
  const Picture({this.photo, this.clip, this.frames = const [], this.width = 0, this.height = 0});

  final Uint8List? photo;
  final AudioClip? clip;

  /// A video's first frames (PNG), for its film strip.
  final List<Uint8List> frames;

  /// A video's size as sealed (what its blocks count over); 0 when unknown.
  final int width;
  final int height;
}
