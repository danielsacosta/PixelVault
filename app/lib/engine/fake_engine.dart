import 'dart:convert';
import 'dart:typed_data';

import 'engine_gateway.dart';

/// Deterministic in-memory engine for widget tests and previews.
///
/// It is content-based, like the real one: sealing writes the secret into the
/// first pixel bytes, and "files" are a tiny header plus raw pixels. So a
/// sealed image survives encode → store → decode exactly as in the app.
class FakeEngine implements EngineGateway {
  FakeEngine({
    this.capacity = 369,
    this.delay = Duration.zero,
    this.survivalReport = const [
      ChannelSurvival(ShareChannel.whatsApp, ShareVerdict.survives),
      ChannelSurvival(ShareChannel.telegram, ShareVerdict.survives),
      ChannelSurvival(ShareChannel.instagram, ShareVerdict.resized),
      ChannelSurvival(ShareChannel.direct, ShareVerdict.survives),
    ],
  });

  final int capacity;
  final Duration delay;
  final List<ChannelSurvival> survivalReport;
  int sealCalls = 0;
  int _keys = 0;

  static const _fileMagic = [0x46, 0x49, 0x4D, 0x47]; // FIMG
  static const _secretMagic = [0x46, 0x4B, 0x50, 0x56]; // FKPV

  /// A fake image file, as a picker would return it.
  static Uint8List file(PvImage image) {
    final b = BytesBuilder()
      ..add(_fileMagic)
      ..add(_u32(image.width))
      ..add(_u32(image.height))
      ..add(image.rgba);
    return b.toBytes();
  }

  /// A plain fake photo file of [width]×[height].
  static Uint8List photo({int width = 64, int height = 64, int shade = 90}) =>
      file(PvImage(width: width, height: height, rgba: Uint8List(width * height * 4)..fillRange(0, width * height * 4, shade)));

  static List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  static int _readU32(Uint8List b, int o) => b[o] << 24 | b[o + 1] << 16 | b[o + 2] << 8 | b[o + 3];
  static bool _starts(Uint8List b, List<int> magic) => b.length >= magic.length && [for (var i = 0; i < magic.length; i++) b[i] == magic[i]].every((x) => x);

  /// Only waits when a delay is set: a zero-delay timer never fires under
  /// widget tests' fake clock until frames are pumped.
  Future<void> _wait() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
  }

  @override
  int capacityImage(int width, int height) => capacity;

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock) async {
    await _wait();
    if (message.isEmpty) throw const EngineFailure(EngineFailureKind.invalidInput, 'empty message');
    if (message.length > capacity) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    final payload = utf8.encode(
      jsonEncode(switch (lock) {
        OpenLock() => {'m': message},
        PasswordLock(:final password, :final hint) => {'m': message, 'p': password, 'h': hint},
      }),
    );
    final head = [..._secretMagic, ..._u32(payload.length), ...payload];
    if (head.length > cover.rgba.length) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    sealCalls++;
    final out = Uint8List.fromList(cover.rgba)..setRange(0, head.length, head);
    return PvImage(width: cover.width, height: cover.height, rgba: out);
  }

  Map<String, dynamic> _find(PvImage image) {
    final px = image.rgba;
    if (!_starts(px, _secretMagic)) throw const EngineFailure(EngineFailureKind.notFound);
    final len = _readU32(px, 4);
    return jsonDecode(utf8.decode(px.sublist(8, 8 + len))) as Map<String, dynamic>;
  }

  @override
  Future<Inspection> inspectImage(PvImage image) async {
    final s = _find(image);
    return s.containsKey('p') ? Inspection(lock: LockType.password, hint: s['h'] as String) : const Inspection(lock: LockType.open, hint: '');
  }

  @override
  Future<RevealData> revealImage(PvImage image, {String? password}) async {
    await _wait();
    final s = _find(image);
    final locked = s.containsKey('p');
    if (locked && s['p'] != password) throw const EngineFailure(EngineFailureKind.wrongKey);
    return RevealData(
      message: s['m'] as String,
      hint: locked ? s['h'] as String : '',
      lock: locked ? LockType.password : LockType.open,
      bitsRead: 4800,
      bytesCorrected: 2,
    );
  }

  @override
  Future<PvImage> decodeImage(Uint8List file) async {
    await _wait();
    if (!_starts(file, _fileMagic) || file.length < 12) throw const EngineFailure(EngineFailureKind.unreadable);
    final w = _readU32(file, 4), h = _readU32(file, 8);
    if (file.length != 12 + w * h * 4) throw const EngineFailure(EngineFailureKind.unreadable);
    return PvImage(width: w, height: h, rgba: Uint8List.fromList(file.sublist(12)));
  }

  @override
  Future<PvImage> prepareCover(Uint8List file) => decodeImage(file);

  @override
  Future<Uint8List> encodePng(PvImage image) async => file(image);

  @override
  Future<List<ChannelSurvival>> survival(PvImage sealed) async {
    _find(sealed);
    return survivalReport;
  }

  @override
  Uint8List vaultNewKey() => Uint8List(32)..fillRange(0, 32, ++_keys);

  @override
  Future<Uint8List> vaultSeal(Uint8List key, Uint8List plain) async => Uint8List.fromList([0xFA, ...key, ...plain]);

  @override
  Future<Uint8List> vaultOpen(Uint8List key, Uint8List blob) async {
    if (blob.length < 33 || blob[0] != 0xFA) throw const EngineFailure(EngineFailureKind.corrupted);
    for (var i = 0; i < 32; i++) {
      if (blob[i + 1] != key[i]) throw const EngineFailure(EngineFailureKind.wrongKey);
    }
    return Uint8List.fromList(blob.sublist(33));
  }
}
