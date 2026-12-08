import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/device_media_port.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

final class _File extends PlatformFile {
  _File(this.bytes);

  final Uint8List bytes;

  @override
  String get name => 'foto.jpg';
  @override
  Uri get uri => Uri.file('/tmp/foto.jpg');
  @override
  XFile get xFile => XFile.fromData(bytes);
  @override
  int? lengthSync() => bytes.length;
  @override
  Future<int?> length() async => bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

class _Picker extends FilePickerPlatform {
  Uint8List? pick;
  Uri? saveAnswer;
  (String, String, Uint8List)? saved;
  FileType? askedType;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    askedType = type;
    return pick == null ? null : _File(pick!);
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saved = (fileName, mimeType, bytes);
    return saveAnswer;
  }
}

class _Share extends SharePlatform {
  ShareParams? last;

  @override
  Future<ShareResult> share(ShareParams params) async {
    last = params;
    return const ShareResult('ok', ShareResultStatus.success);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MemoryMediaPort', () {
    test('picks from its queue, then cancels', () async {
      final m = MemoryMediaPort(
        picks: [
          Uint8List.fromList([1]),
        ],
      );
      m.willPick(null);
      expect(await m.pick(MediaFormat.audio), [1]);
      expect(await m.pick(), isNull);
      expect(await m.pick(MediaFormat.video), isNull);
      expect(m.asked, [MediaFormat.audio, null, MediaFormat.video]);
    });

    test('records shares and saves; save can be cancelled', () async {
      final m = MemoryMediaPort();
      final f = Uint8List.fromList([2]);
      await m.share(f, name: 'a.png');
      expect(await m.save(f, name: 'b.png'), isTrue);
      m.saveAccepted = false;
      expect(await m.save(f, name: 'c.png'), isFalse);
      expect(m.shared.single.$1, 'a.png');
      expect(m.saved.map((s) => s.$1), ['b.png']);
    });

    test('incoming files reach listeners', () async {
      final m = MemoryMediaPort();
      final got = m.incoming.first;
      m.receive(Uint8List.fromList([3]));
      expect(await got, [3]);
    });
  });

  group('DeviceMediaPort', () {
    late _Picker picker;
    late _Share sharer;
    const channel = MethodChannel('pixelvault/incoming-test');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    setUp(() {
      picker = _Picker();
      sharer = _Share();
      FilePickerPlatform.instance = picker;
      SharePlatform.instance = sharer;
    });

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('picks by format, and reads the bytes', () async {
      final port = DeviceMediaPort(channel: channel);
      expect(await port.pick(MediaFormat.image), isNull);
      expect(picker.askedType, FileType.image);
      picker.pick = Uint8List.fromList([9, 9]);
      expect(await port.pick(MediaFormat.audio), [9, 9]);
      expect(picker.askedType, FileType.audio);
      await port.pick(MediaFormat.video);
      expect(picker.askedType, FileType.video);
      await port.pick();
      expect(picker.askedType, FileType.any);
    });

    test('file names give the extension and the mime type', () {
      expect(MediaFormat.values.map(extensionOf), ['png', 'wav', 'mp4']);
      expect([mimeOf('a.png'), mimeOf('a.wav'), mimeOf('a.mp4'), mimeOf('a')], ['image/png', 'audio/wav', 'video/mp4', 'image/png']);
    });

    test('shares and saves the PNG under its name', () async {
      final port = DeviceMediaPort(channel: channel);
      final f = Uint8List.fromList([1, 2]);
      await port.share(f, name: 'pixelvault-1.png');
      expect(sharer.last!.fileNameOverrides, ['pixelvault-1.png']);
      expect(sharer.last!.files!.single.mimeType, 'image/png');
      expect(await port.save(f, name: 'pixelvault-1.png'), isFalse);
      picker.saveAnswer = Uri.file('/tmp/pixelvault-1.png');
      expect(await port.save(f, name: 'pixelvault-1.png'), isTrue);
      expect(picker.saved!.$2, 'image/png');
    });

    test('delivers the launch file, then files the native side pushes', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'takeInitial' ? Uint8List.fromList([7]) : null);
      final port = DeviceMediaPort(channel: channel);
      final got = <Uint8List>[];
      final sub = port.incoming.listen(got.add);
      await pumpEventQueue();
      expect(got.single, [7]);
      await messenger.handlePlatformMessage(channel.name, const StandardMethodCodec().encodeMethodCall(MethodCall('file', Uint8List.fromList([8]))), (_) {});
      await pumpEventQueue();
      expect(got.last, [8]);
      await sub.cancel();
    });

    test('desktop builds without the channel simply receive nothing', () async {
      final port = DeviceMediaPort(channel: channel);
      final got = <Uint8List>[];
      final sub = port.incoming.listen(got.add);
      await pumpEventQueue();
      expect(got, isEmpty);
      await sub.cancel();
    });
  });
}
