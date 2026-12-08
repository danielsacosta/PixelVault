import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../engine/engine_gateway.dart';
import 'media_port.dart';

/// [MediaPort] on a real phone: system pickers, share sheet and the
/// `pixelvault/incoming` channel fed by MainActivity (Android) and
/// AppDelegate (iOS) when another app sends PixelVault a file.
class DeviceMediaPort implements MediaPort {
  DeviceMediaPort({this.channel = const MethodChannel('pixelvault/incoming')});

  /// Fed by the native side; replaceable in tests.
  final MethodChannel channel;
  StreamController<Uint8List>? _incoming;

  @override
  Future<Uint8List?> pick([MediaFormat? format]) async {
    // "Revelar" takes any of the three, voice notes included: any file.
    final type = switch (format) {
      MediaFormat.image => FileType.image,
      MediaFormat.audio => FileType.audio,
      MediaFormat.video => FileType.video,
      null => FileType.any,
    };
    final picked = await FilePicker.pickFile(type: type);
    return picked?.readAsBytes();
  }

  @override
  Future<void> share(Uint8List file, {required String name}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(file, mimeType: mimeOf(name), name: name)],
        fileNameOverrides: [name],
      ),
    );
  }

  @override
  Future<bool> save(Uint8List file, {required String name}) async {
    final uri = await FilePicker.saveFile(fileName: name, bytes: file, mimeType: mimeOf(name));
    return uri != null;
  }

  @override
  Stream<Uint8List> get incoming => (_incoming ??= StreamController<Uint8List>.broadcast(onListen: _listen)).stream;

  Future<void> _listen() async {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'file' && call.arguments is Uint8List) _incoming?.add(call.arguments as Uint8List);
    });
    try {
      // The file that launched the app, if any (cold start from a share).
      final first = await channel.invokeMethod<Uint8List>('takeInitial');
      if (first != null) _incoming?.add(first);
    } on MissingPluginException {
      // Desktop builds (E2E) have no share intents.
    }
  }
}
