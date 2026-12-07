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
  int _identities = 0;

  /// The last sender card passed to [sealImage].
  SealSender? lastSender;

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

  /// Open-lock capacity minus what the hint and the card take; "Solo para"
  /// costs 96 bytes like the real lock. Locks that cannot seal hold nothing.
  @override
  int messageCapacity(int width, int height, LockType lock, {int hintBytes = 0, int? senderNameBytes}) => switch (lock) {
    LockType.timeLock || LockType.shares => 0,
    _ => capacity - hintBytes - (senderNameBytes == null ? 0 : 33 + senderNameBytes) - (lock == LockType.recipient ? 96 : 0),
  };

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock, {SealSender? sender}) async {
    await _wait();
    if (message.isEmpty) throw const EngineFailure(EngineFailureKind.invalidInput, 'empty message');
    final hint = lock is PasswordLock ? utf8.encode(lock.hint).length : 0;
    final type = switch (lock) {
      OpenLock() => LockType.open,
      PasswordLock() => LockType.password,
      RecipientLock() => LockType.recipient,
    };
    final room = messageCapacity(cover.width, cover.height, type, hintBytes: hint, senderNameBytes: sender == null ? null : utf8.encode(sender.name).length);
    if (utf8.encode(message).length > room) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    if (lock is RecipientLock && sender == null) throw const EngineFailure(EngineFailureKind.invalidInput, 'recipient lock needs a sender');
    lastSender = sender;
    final payload = utf8.encode(
      jsonEncode({
        'm': message,
        if (sender != null) 'c': {'k': _hex(identityPublic(sender.secret)), 'n': sender.name},
        ...switch (lock) {
          OpenLock() => const <String, String>{},
          PasswordLock(:final password, :final hint) => {'p': password, 'h': hint},
          RecipientLock(:final public) => {'r': _hex(public)},
        },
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
    if (s.containsKey('r')) return const Inspection(lock: LockType.recipient, hint: '');
    return s.containsKey('p') ? Inspection(lock: LockType.password, hint: s['h'] as String) : const Inspection(lock: LockType.open, hint: '');
  }

  @override
  Future<RevealData> revealImage(PvImage image, {String? password, Uint8List? identity}) async {
    await _wait();
    final s = _find(image);
    final locked = s.containsKey('p');
    final recipient = s['r'] as String?;
    if (locked && s['p'] != password) throw const EngineFailure(EngineFailureKind.wrongKey);
    if (recipient != null && (identity == null || _hex(identityPublic(identity)) != recipient)) {
      throw const EngineFailure(EngineFailureKind.notForYou);
    }
    final card = s['c'] as Map<String, dynamic>?;
    return RevealData(
      message: s['m'] as String,
      hint: locked ? s['h'] as String : '',
      lock: recipient != null
          ? LockType.recipient
          : locked
          ? LockType.password
          : LockType.open,
      bitsRead: 4800,
      bytesCorrected: 2,
      sender: card == null ? null : SenderCard(public: _unhex(card['k'] as String), name: card['n'] as String, verified: recipient != null),
    );
  }

  static String _hex(Uint8List b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  static Uint8List _unhex(String h) => Uint8List.fromList([for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

  /// Identity secrets are counters; the public key is the secret xor 0x5A.
  @override
  Uint8List identityNew() => Uint8List(32)..fillRange(0, 32, ++_identities);

  @override
  Uint8List identityPublic(Uint8List secret) {
    if (secret.length != 32) throw const EngineFailure(EngineFailureKind.invalidInput, 'key');
    return Uint8List.fromList([for (final b in secret) b ^ 0x5A]);
  }

  static const _codePrefix = 'pixelvault:c1:';

  @override
  String connectionCode(Uint8List public, String name) {
    if (public.length != 32 || name.trim().isEmpty || name.trim() != name) throw const EngineFailure(EngineFailureKind.invalidInput, 'code');
    return '$_codePrefix${base64Url.encode([...public, ...utf8.encode(name)])}';
  }

  @override
  ConnectionCard parseConnectionCode(String code) {
    const bad = EngineFailure(EngineFailureKind.invalidInput, 'connection code');
    final t = code.trim();
    if (!t.startsWith(_codePrefix)) throw bad;
    try {
      final data = base64Url.decode(t.substring(_codePrefix.length));
      if (data.length < 33) throw bad;
      return ConnectionCard(public: Uint8List.fromList(data.sublist(0, 32)), name: utf8.decode(data.sublist(32)));
    } on FormatException {
      throw bad;
    }
  }

  @override
  String safetyCode(Uint8List a, Uint8List b) {
    var n = 0;
    for (var i = 0; i < 32; i++) {
      n = (n * 31 + (a[i] ^ b[i]) + a[i] + b[i]) % 1000000000000;
    }
    final d = n.toString().padLeft(12, '0');
    return '${d.substring(0, 4)} ${d.substring(4, 8)} ${d.substring(8)}';
  }

  @override
  QrMatrix qrMatrix(String text) {
    const size = 21;
    final h = text.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    return QrMatrix(size: size, modules: Uint8List.fromList([for (var i = 0; i < size * size; i++) (h >> (i % 31) ^ i) & 1]));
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
