import 'dart:convert';
import 'dart:typed_data';

import 'engine_gateway.dart';

/// Deterministic in-memory engine for widget tests and previews.
///
/// It is content-based, like the real one: sealing writes the secret into the
/// first pixel bytes, and "files" are a tiny header plus raw pixels. So a
/// sealed image survives encode → store → decode exactly as in the app.
/// Audio and video "files" are a header plus room the secret is written in.
/// "Tiempo" counts: the puzzle is solved when the count reaches its squarings.
class FakeEngine implements EngineGateway {
  FakeEngine({
    this.capacity = 369,
    this.delay = Duration.zero,
    this.squaringsPerSecond = 1000,
    this.survivalReport = const [
      ChannelSurvival(ShareChannel.whatsApp, ShareVerdict.survives),
      ChannelSurvival(ShareChannel.telegram, ShareVerdict.survives),
      ChannelSurvival(ShareChannel.instagram, ShareVerdict.resized),
      ChannelSurvival(ShareChannel.direct, ShareVerdict.survives),
    ],
    this.clipSurvival = const [
      ChannelSurvival(ShareChannel.whatsApp, ShareVerdict.survives),
      ChannelSurvival(ShareChannel.telegram, ShareVerdict.compressed),
      ChannelSurvival(ShareChannel.direct, ShareVerdict.survives),
    ],
  });

  final int capacity;
  final Duration delay;
  final int squaringsPerSecond;
  final List<ChannelSurvival> survivalReport;

  /// What [audioSurvival] and [videoSurvival] report.
  final List<ChannelSurvival> clipSurvival;

  /// Steps [timeLockStep] was asked for, in order.
  final timeSteps = <int>[];
  int sealCalls = 0;
  int _keys = 0;
  int _identities = 0;

  /// The last sender card passed to [sealImage].
  SealSender? lastSender;

  static const _fileMagic = [0x46, 0x49, 0x4D, 0x47]; // FIMG
  static const _audioMagic = [0x46, 0x41, 0x55, 0x44]; // FAUD
  static const _videoMagic = [0x46, 0x56, 0x49, 0x44]; // FVID
  static const _secretMagic = [0x46, 0x4B, 0x50, 0x56]; // FKPV
  static const _clipHeader = 20;
  static const _clipRoom = 4096;
  static final _modulus = Uint8List.fromList([7, 7, 7]);

  /// Overhead of the "Tiempo" lock, like the real one.
  static const timeOverhead = 282;

  /// A fake audio file, [seconds] long at [rate]. Over 600 s (10 minutes) it reads as too long, like the real engine.
  static Uint8List audio({int seconds = 20, int rate = 44100}) => _clip(_audioMagic, [rate, seconds * rate, seconds * 1000, 0]);

  /// A fake video file of [width]×[height], [frames] frames at 30 fps. Over 600 s it reads as too long.
  static Uint8List video({int width = 640, int height = 352, int frames = 90}) => _clip(_videoMagic, [width, height, frames, frames * 1000 ~/ 30]);

  static Uint8List _clip(List<int> magic, List<int> fields) {
    final b = BytesBuilder()..add(magic);
    for (final f in fields) {
      b.add(_u32(f));
    }
    b.add(Uint8List(_clipRoom));
    return b.toBytes();
  }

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
  /// costs 96 bytes and "Tiempo" 282, like the real locks. "Partes" holds nothing yet.
  @override
  int messageCapacity(int width, int height, LockType lock, {int hintBytes = 0, int? senderNameBytes}) => _room(capacity, lock, hintBytes, senderNameBytes);

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock, {SealSender? sender}) async {
    await _wait();
    final room = messageCapacity(cover.width, cover.height, _type(lock), hintBytes: _hintBytes(lock), senderNameBytes: _nameBytes(sender));
    final head = _secret(message, lock, sender, room);
    if (head.length > cover.rgba.length) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    sealCalls++;
    final out = Uint8List.fromList(cover.rgba)..setRange(0, head.length, head);
    return PvImage(width: cover.width, height: cover.height, rgba: out);
  }

  static LockType _type(LockChoice lock) => switch (lock) {
    OpenLock() => LockType.open,
    PasswordLock() => LockType.password,
    RecipientLock() => LockType.recipient,
    TimeLock() => LockType.timeLock,
  };

  static int _hintBytes(LockChoice lock) => lock is PasswordLock ? utf8.encode(lock.hint).length : 0;
  static int? _nameBytes(SealSender? s) => s == null ? null : utf8.encode(s.name).length;

  /// The secret as the fake writes it: magic, length and a JSON payload.
  List<int> _secret(String message, LockChoice lock, SealSender? sender, int room) {
    if (message.isEmpty) throw const EngineFailure(EngineFailureKind.invalidInput, 'empty message');
    if (utf8.encode(message).length > room) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    if (lock is RecipientLock && sender == null) throw const EngineFailure(EngineFailureKind.invalidInput, 'recipient lock needs a sender');
    lastSender = sender;
    final payload = utf8.encode(
      jsonEncode({
        'm': message,
        if (sender != null) 'c': {'k': _hex(identityPublic(sender.secret)), 'n': sender.name},
        ...switch (lock) {
          OpenLock() => const <String, Object>{},
          PasswordLock(:final password, :final hint) => {'p': password, 'h': hint},
          RecipientLock(:final public) => {'r': _hex(public)},
          TimeLock(:final squarings) => {'t': squarings},
        },
      }),
    );
    return [..._secretMagic, ..._u32(payload.length), ...payload];
  }

  Map<String, dynamic> _find(PvImage image) => _findAt(image.rgba, 0);

  static Map<String, dynamic> _findAt(Uint8List bytes, int at) {
    if (bytes.length < at + 8 || !_starts(bytes.sublist(at), _secretMagic)) throw const EngineFailure(EngineFailureKind.notFound);
    final len = _readU32(bytes, at + 4);
    return jsonDecode(utf8.decode(bytes.sublist(at + 8, at + 8 + len))) as Map<String, dynamic>;
  }

  static Inspection _inspect(Map<String, dynamic> s) {
    final t = s['t'] as int?;
    return switch (s) {
      _ when s.containsKey('r') => const Inspection(lock: LockType.recipient, hint: ''),
      _ when t != null => Inspection(
        lock: LockType.timeLock,
        hint: '',
        time: TimePuzzle(modulus: _modulus, squarings: t),
      ),
      _ when s.containsKey('p') => Inspection(lock: LockType.password, hint: s['h'] as String),
      _ => const Inspection(lock: LockType.open, hint: ''),
    };
  }

  @override
  Future<Inspection> inspectImage(PvImage image) async => _inspect(_find(image));

  @override
  Future<RevealData> revealImage(PvImage image, Unlock unlock) async {
    await _wait();
    return _open(_find(image), unlock);
  }

  RevealData _open(Map<String, dynamic> s, Unlock unlock) {
    final locked = s.containsKey('p');
    final recipient = s['r'] as String?;
    final time = s['t'] as int?;
    if (locked && s['p'] != unlock.password) throw const EngineFailure(EngineFailureKind.wrongKey);
    if (time != null && _count(unlock.time) != time) throw const EngineFailure(EngineFailureKind.wrongKey);
    final identity = unlock.identity;
    if (recipient != null && (identity == null || _hex(identityPublic(identity)) != recipient)) {
      throw const EngineFailure(EngineFailureKind.notForYou);
    }
    final card = s['c'] as Map<String, dynamic>?;
    return RevealData(
      message: s['m'] as String,
      hint: locked ? s['h'] as String : '',
      lock: _inspect(s).lock,
      bitsRead: 4800,
      bytesCorrected: 2,
      sender: card == null ? null : SenderCard(public: _unhex(card['k'] as String), name: card['n'] as String, verified: recipient != null),
    );
  }

  static int _count(Uint8List? x) => x == null ? -1 : x.fold(0, (a, b) => a * 256 + b);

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

  // ------------------------------------------------------------ audio, video

  @override
  MediaFormat? mediaKind(Uint8List file) => _starts(file, _fileMagic)
      ? MediaFormat.image
      : _starts(file, _audioMagic)
      ? MediaFormat.audio
      : _starts(file, _videoMagic)
      ? MediaFormat.video
      : null;

  List<int> _fields(Uint8List file, List<int> magic) {
    if (!_starts(file, magic) || file.length < _clipHeader) throw const EngineFailure(EngineFailureKind.unreadable);
    return [for (var i = 0; i < 4; i++) _readU32(file, 4 + 4 * i)];
  }

  @override
  Future<AudioClip> audioInfo(Uint8List file) async {
    await _wait();
    final [rate, frames, ms, _] = _fields(file, _audioMagic);
    if (ms > 600000) throw const EngineFailure(EngineFailureKind.tooLong, '600');
    const columns = 8, rows = 4;
    return AudioClip(
      rate: rate,
      channels: 1,
      frames: frames,
      durationMs: ms,
      spectrum: Uint8List.fromList([for (var i = 0; i < columns * rows; i++) (i * 37) % 256]),
      columns: columns,
      rows: rows,
    );
  }

  /// A second of audio holds 4 bytes of frame, about what the real dense layout does.
  @override
  int audioMessageCapacity(AudioClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes}) =>
      _room(clip.durationMs ~/ 250, lock, hintBytes, senderNameBytes);

  int _room(int container, LockType lock, int hintBytes, int? senderNameBytes) => switch (lock) {
    LockType.shares => 0,
    _ =>
      container -
          hintBytes -
          (senderNameBytes == null ? 0 : 33 + senderNameBytes) -
          switch (lock) {
            LockType.recipient => 96,
            LockType.timeLock => timeOverhead,
            _ => 0,
          },
  };

  Future<Uint8List> _sealClip(Uint8List file, int room, String message, LockChoice lock, SealSender? sender) async {
    final head = _secret(message, lock, sender, room);
    if (head.length > _clipRoom) throw const EngineFailure(EngineFailureKind.capacityExceeded);
    sealCalls++;
    return Uint8List.fromList(file)..setRange(_clipHeader, _clipHeader + head.length, head);
  }

  @override
  Future<Uint8List> sealAudio(Uint8List file, String message, LockChoice lock, {SealSender? sender}) async {
    final clip = await audioInfo(file);
    final room = audioMessageCapacity(clip, _type(lock), hintBytes: _hintBytes(lock), senderNameBytes: _nameBytes(sender));
    return _sealClip(file, room, message, lock, sender);
  }

  Map<String, dynamic> _findClip(Uint8List file, List<int> magic) {
    _fields(file, magic);
    return _findAt(file, _clipHeader);
  }

  @override
  Future<Inspection> inspectAudio(Uint8List file) async => _inspect(_findClip(file, _audioMagic));

  @override
  Future<RevealData> revealAudio(Uint8List file, Unlock unlock) async {
    await _wait();
    return _open(_findClip(file, _audioMagic), unlock);
  }

  @override
  Future<List<ChannelSurvival>> audioSurvival(Uint8List sealed) async {
    _findClip(sealed, _audioMagic);
    return clipSurvival;
  }

  @override
  Future<VideoClip> videoInfo(Uint8List file) async {
    await _wait();
    final [w, h, frames, ms] = _fields(file, _videoMagic);
    if (ms > 600000) throw const EngineFailure(EngineFailureKind.tooLong, '600');
    return VideoClip(
      width: w,
      height: h,
      frames: frames,
      durationMs: ms,
      hasAudio: true,
      poster: PvImage(width: 4, height: 4, rgba: Uint8List(64)),
    );
  }

  /// One frame in three holds a bit per 8×8 block, about a quarter of it message.
  @override
  int videoMessageCapacity(VideoClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes}) =>
      _room(((clip.frames + 2) ~/ 3) * (clip.width ~/ 8) * (clip.height ~/ 8) ~/ 32, lock, hintBytes, senderNameBytes);

  @override
  Future<Uint8List> sealVideo(Uint8List file, String message, LockChoice lock, {SealSender? sender}) async {
    final clip = await videoInfo(file);
    final room = videoMessageCapacity(clip, _type(lock), hintBytes: _hintBytes(lock), senderNameBytes: _nameBytes(sender));
    return _sealClip(file, room, message, lock, sender);
  }

  @override
  Future<Inspection> inspectVideo(Uint8List file) async => _inspect(_findClip(file, _videoMagic));

  @override
  Future<RevealData> revealVideo(Uint8List file, Unlock unlock) async {
    await _wait();
    return _open(_findClip(file, _videoMagic), unlock);
  }

  @override
  Future<List<ChannelSurvival>> videoSurvival(Uint8List sealed) async {
    _findClip(sealed, _videoMagic);
    return clipSurvival;
  }

  // ------------------------------------------------------------ time lock

  @override
  Future<int> timeLockSquarings(int seconds) async => seconds * squaringsPerSecond;

  @override
  Future<Uint8List> timeLockStep(Uint8List modulus, Uint8List? x, int steps) async {
    await _wait();
    if (modulus.isEmpty) throw const EngineFailure(EngineFailureKind.invalidInput, 'modulus');
    timeSteps.add(steps);
    return Uint8List.fromList(_u32((x == null ? 0 : _count(x)) + steps));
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
