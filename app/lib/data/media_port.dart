import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/engine_gateway.dart';

/// The app's doors to the phone's files: pick a photo, an audio or a video,
/// share or save a file, and files other apps send to PixelVault. Features
/// only see this interface.
abstract interface class MediaPort {
  /// A file of [format] the user picks (any of the three when null), or null if they cancel.
  Future<Uint8List?> pick([MediaFormat? format]);

  /// Opens the system share sheet with [file].
  Future<void> share(Uint8List file, {required String name});

  /// Asks where to save [file]; false if the user cancels.
  Future<bool> save(Uint8List file, {required String name});

  /// Files shared to PixelVault from other apps (share sheet, "Open in").
  Stream<Uint8List> get incoming;
}

/// Scripted port for widget tests and E2E: picks come from a queue, shares
/// and saves are recorded, incoming files are pushed by the test.
class MemoryMediaPort implements MediaPort {
  MemoryMediaPort({Iterable<Uint8List?> picks = const []}) : _picks = Queue.of(picks);

  final Queue<Uint8List?> _picks;
  final shared = <(String, Uint8List)>[];
  final saved = <(String, Uint8List)>[];
  final _incoming = StreamController<Uint8List>.broadcast();

  /// Answer of the next save dialog.
  bool saveAccepted = true;

  /// Formats asked for, in order (null = any).
  final asked = <MediaFormat?>[];

  /// Queues what the next [pick] returns (null = the user cancels).
  void willPick(Uint8List? file) => _picks.add(file);

  /// Simulates another app sharing [file] to PixelVault.
  void receive(Uint8List file) => _incoming.add(file);

  @override
  Future<Uint8List?> pick([MediaFormat? format]) async {
    asked.add(format);
    return _picks.isEmpty ? null : _picks.removeFirst();
  }

  @override
  Future<void> share(Uint8List file, {required String name}) async => shared.add((name, file));

  @override
  Future<bool> save(Uint8List file, {required String name}) async {
    if (saveAccepted) saved.add((name, file));
    return saveAccepted;
  }

  @override
  Stream<Uint8List> get incoming => _incoming.stream;
}

/// The extension a file of [format] is shared and saved with.
String extensionOf(MediaFormat format) => switch (format) {
  MediaFormat.image => 'png',
  MediaFormat.audio => 'wav',
  MediaFormat.video => 'mp4',
};

/// MIME type for a file name PixelVault writes.
String mimeOf(String name) => switch (name.split('.').last.toLowerCase()) {
  'wav' => 'audio/wav',
  'mp4' => 'video/mp4',
  _ => 'image/png',
};

/// Overridden in `buildApp`.
final mediaPortProvider = Provider<MediaPort>((ref) => MemoryMediaPort());
