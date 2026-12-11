import 'dart:typed_data';

import '../src/rust/api/engine.dart' as rust;
import 'engine_gateway.dart';

/// [EngineGateway] backed by the Rust engine through flutter_rust_bridge.
class RustEngine implements EngineGateway {
  const RustEngine();

  @override
  int messageCapacity(int width, int height, LockType lock, {int hintBytes = 0, int? senderNameBytes}) =>
      rust.messageCapacity(width: width, height: height, lock: foundLock(lock), hintBytes: hintBytes, senderNameBytes: senderNameBytes);

  @override
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock, {SealSender? sender}) => _guard(() async {
    final out = await rust.sealImage(
      width: cover.width,
      height: cover.height,
      rgba: cover.rgba,
      message: message,
      lock: sealLock(lock),
      sender: _sender(sender),
    );
    return PvImage(width: cover.width, height: cover.height, rgba: Uint8List.fromList(out));
  });

  @override
  Future<Inspection> inspectImage(PvImage image) =>
      _guard(() async => mapInspection(await rust.inspectImage(width: image.width, height: image.height, rgba: image.rgba)));

  @override
  Future<RevealData> revealImage(PvImage image, Unlock unlock) =>
      _guard(() async => mapReveal(await rust.revealImage(width: image.width, height: image.height, rgba: image.rgba, unlock: unlockWith(unlock))));

  @override
  Future<SealPlan> planImage(int width, int height, String message, LockChoice lock, {SealSender? sender}) =>
      _guard(() async => mapPlan(await rust.planImage(width: width, height: height, message: message, lock: sealLock(lock), sender: _sender(sender))));

  @override
  Future<PvImage> sealImageWith(PvImage cover, SealPlan plan) => _guard(() async {
    final out = await rust.sealImageWith(width: cover.width, height: cover.height, rgba: cover.rgba, bits: plan.bits);
    return PvImage(width: cover.width, height: cover.height, rgba: Uint8List.fromList(out));
  });

  @override
  Uint8List identityNew() => Uint8List.fromList(rust.identityNew());

  @override
  Uint8List identityPublic(Uint8List secret) => _sync(() => Uint8List.fromList(rust.identityPublic(secret: secret)));

  @override
  String connectionCode(Uint8List public, String name) => _sync(() => rust.connectionCode(public: public, name: name));

  @override
  ConnectionCard parseConnectionCode(String code) => _sync(() {
    final c = rust.parseConnectionCode(code: code);
    return ConnectionCard(public: Uint8List.fromList(c.public), name: c.name);
  });

  @override
  String safetyCode(Uint8List a, Uint8List b) => _sync(() => rust.safetyCode(a: a, b: b));

  @override
  QrMatrix qrMatrix(String text) => _sync(() {
    final q = rust.qrMatrix(text: text);
    return QrMatrix(size: q.size, modules: Uint8List.fromList(q.modules));
  });

  @override
  Future<PvImage> prepareCover(Uint8List file) => _guard(() async => _image(await rust.prepareCover(file: file)));

  @override
  Future<PvImage> decodeImage(Uint8List file) => _guard(() async => _image(await rust.decodeImage(file: file)));

  @override
  Future<Uint8List> encodePng(PvImage image) =>
      _guard(() async => Uint8List.fromList(await rust.encodePng(width: image.width, height: image.height, rgba: image.rgba)));

  @override
  Future<List<ChannelSurvival>> survival(PvImage sealed) => _guard(() async {
    return mapSurvival(await rust.survival(width: sealed.width, height: sealed.height, rgba: sealed.rgba));
  });

  @override
  Uint8List vaultNewKey() => Uint8List.fromList(rust.vaultNewKey());

  @override
  Future<Uint8List> vaultSeal(Uint8List key, Uint8List plain) => _guard(() async => Uint8List.fromList(await rust.vaultSeal(key: key, plain: plain)));

  @override
  Future<Uint8List> vaultOpen(Uint8List key, Uint8List blob) => _guard(() async => Uint8List.fromList(await rust.vaultOpen(key: key, blob: blob)));

  @override
  MediaFormat? mediaKind(Uint8List file) => switch (rust.mediaKind(file: file)) {
    rust.FileKind.image => MediaFormat.image,
    rust.FileKind.audio => MediaFormat.audio,
    rust.FileKind.video => MediaFormat.video,
    null => null,
  };

  @override
  Future<AudioClip> audioInfo(Uint8List file) => _guard(() async => mapAudio(await rust.audioInfo(file: file)));

  @override
  int audioMessageCapacity(AudioClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes}) => rust.audioMessageCapacity(
    frames: BigInt.from(clip.frames),
    rate: clip.rate,
    lock: foundLock(lock),
    hintBytes: hintBytes,
    senderNameBytes: senderNameBytes,
  );

  @override
  Future<Uint8List> sealAudio(Uint8List file, String message, LockChoice lock, {SealSender? sender}) =>
      _guard(() => rust.sealAudio(file: file, message: message, lock: sealLock(lock), sender: _sender(sender)));

  @override
  Future<SealPlan> planAudio(AudioClip clip, String message, LockChoice lock, {SealSender? sender}) => _guard(
    () async =>
        mapPlan(await rust.planAudio(frames: BigInt.from(clip.frames), rate: clip.rate, message: message, lock: sealLock(lock), sender: _sender(sender))),
  );

  @override
  Future<Uint8List> sealAudioWith(Uint8List file, SealPlan plan) => _guard(() => rust.sealAudioWith(file: file, bits: plan.bits, layout: plan.layout));

  @override
  Future<Inspection> inspectAudio(Uint8List file) => _guard(() async => mapInspection(await rust.inspectAudio(file: file)));

  @override
  Future<RevealData> revealAudio(Uint8List file, Unlock unlock) =>
      _guard(() async => mapReveal(await rust.revealAudio(file: file, unlock: unlockWith(unlock))));

  @override
  Future<List<ChannelSurvival>> audioSurvival(Uint8List sealed) => _guard(() async => mapSurvival(await rust.audioSurvival(file: sealed)));

  @override
  Future<VideoClip> videoInfo(Uint8List file) => _guard(() async => mapVideo(await rust.videoInfo(file: file)));

  @override
  int videoMessageCapacity(VideoClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes}) => rust.videoMessageCapacity(
    frames: clip.frames,
    width: clip.width,
    height: clip.height,
    lock: foundLock(lock),
    hintBytes: hintBytes,
    senderNameBytes: senderNameBytes,
  );

  @override
  Future<Uint8List> sealVideo(Uint8List file, String message, LockChoice lock, {SealSender? sender}) =>
      _guard(() => rust.sealVideo(file: file, message: message, lock: sealLock(lock), sender: _sender(sender)));

  @override
  Future<SealPlan> planVideo(Uint8List file, String message, LockChoice lock, {SealSender? sender}) =>
      _guard(() async => mapPlan(await rust.planVideo(file: file, message: message, lock: sealLock(lock), sender: _sender(sender))));

  @override
  Future<Uint8List> sealVideoWith(Uint8List file, SealPlan plan) => _guard(() => rust.sealVideoWith(file: file, bits: plan.bits));

  @override
  Future<Inspection> inspectVideo(Uint8List file) => _guard(() async => mapInspection(await rust.inspectVideo(file: file)));

  @override
  Future<RevealData> revealVideo(Uint8List file, Unlock unlock) =>
      _guard(() async => mapReveal(await rust.revealVideo(file: file, unlock: unlockWith(unlock))));

  @override
  Future<List<ChannelSurvival>> videoSurvival(Uint8List sealed) => _guard(() async => mapSurvival(await rust.videoSurvival(file: sealed)));

  @override
  Future<int> timeLockSquarings(int seconds) async => (await rust.timeLockSquarings(seconds: seconds)).toInt();

  @override
  Future<Uint8List> timeLockStep(Uint8List modulus, Uint8List? x, int steps) =>
      _guard(() => rust.timeLockStep(modulus: modulus, x: x, steps: BigInt.from(steps)));

  static rust.SealSender? _sender(SealSender? s) => s == null ? null : rust.SealSender(secret: s.secret, name: s.name);

  static rust.SealLock sealLock(LockChoice lock) => switch (lock) {
    OpenLock() => const rust.SealLock.open(),
    PasswordLock(:final password, :final hint) => rust.SealLock.password(password: password, hint: hint),
    RecipientLock(:final public) => rust.SealLock.recipient(public: public),
    TimeLock(:final squarings) => rust.SealLock.time(squarings: BigInt.from(squarings)),
  };

  static rust.UnlockWith unlockWith(Unlock u) => rust.UnlockWith(password: u.password, identity: u.identity, time: u.time);

  static Inspection mapInspection(rust.InspectResult i) {
    final t = i.time;
    return Inspection(
      lock: mapLock(i.lock),
      hint: i.hint,
      time: t == null ? null : TimePuzzle(modulus: Uint8List.fromList(t.modulus), squarings: t.squarings.toInt()),
    );
  }

  static RevealData mapReveal(rust.RevealResult r) {
    final s = r.sender;
    return RevealData(
      message: r.message,
      hint: r.hint,
      lock: mapLock(r.lock),
      bitsRead: r.bitsRead,
      bytesCorrected: r.bytesCorrected,
      sender: s == null ? null : SenderCard(public: Uint8List.fromList(s.public), name: s.name, verified: s.verified),
      written: r.written == null ? null : Uint8List.fromList(r.written!),
      map: r.map == null ? null : mapCarrier(r.map!),
    );
  }

  static SealPlan mapPlan(rust.SealPlan p) =>
      SealPlan(bits: Uint8List.fromList(p.bits), written: Uint8List.fromList(p.written), map: mapCarrier(p.map), layout: p.layout);

  static CarrierMap mapCarrier(rust.CarrierLayout m) => switch (m) {
    rust.CarrierLayout_Blocks(:final columns, :final rows, :final frames) => BlockMap(columns: columns, rows: rows, frames: List.of(frames)),
    rust.CarrierLayout_Cells(:final blockMs, :final bands, :final pilotEvery, :final chunkBlocks, :final cells) => CellMap(
      blockMs: blockMs,
      bands: [for (var i = 0; i + 1 < bands.length; i += 2) (bands[i], bands[i + 1])],
      pilotEvery: pilotEvery,
      chunkBlocks: chunkBlocks,
      cells: List.of(cells),
    ),
  };

  static List<ChannelSurvival> mapSurvival(List<rust.ChannelSurvival> report) => [
    for (final r in report) ChannelSurvival(mapChannel(r.channel), mapVerdict(r.verdict)),
  ];

  static AudioClip mapAudio(rust.AudioClip a) => AudioClip(
    rate: a.rate,
    channels: a.channels,
    frames: a.frames.toInt(),
    durationMs: a.durationMs.toInt(),
    spectrum: Uint8List.fromList(a.spectrum),
    columns: a.columns,
    rows: a.rows,
    detail: a.detail ?? const [],
    wave: a.wave ?? const [],
  );

  static VideoClip mapVideo(rust.VideoClip v) => VideoClip(
    width: v.width,
    height: v.height,
    frames: v.frames,
    durationMs: v.durationMs.toInt(),
    hasAudio: v.hasAudio,
    poster: _image(v.poster),
    strip: [for (final f in v.strip ?? const <rust.ImageData>[]) _image(f)],
  );

  static PvImage _image(rust.ImageData d) => PvImage(width: d.width, height: d.height, rgba: Uint8List.fromList(d.rgba));

  static ShareChannel mapChannel(rust.ShareChannel c) => switch (c) {
    rust.ShareChannel.whatsApp => ShareChannel.whatsApp,
    rust.ShareChannel.telegram => ShareChannel.telegram,
    rust.ShareChannel.instagram => ShareChannel.instagram,
    rust.ShareChannel.direct => ShareChannel.direct,
  };

  static ShareVerdict mapVerdict(rust.ShareVerdict v) => switch (v) {
    rust.ShareVerdict.survives => ShareVerdict.survives,
    rust.ShareVerdict.resized => ShareVerdict.resized,
    rust.ShareVerdict.compressed => ShareVerdict.compressed,
  };

  static LockType mapLock(rust.FoundLock l) => switch (l) {
    rust.FoundLock.open => LockType.open,
    rust.FoundLock.password => LockType.password,
    rust.FoundLock.recipient => LockType.recipient,
    rust.FoundLock.timeLock => LockType.timeLock,
    rust.FoundLock.shares => LockType.shares,
  };

  static rust.FoundLock foundLock(LockType l) => switch (l) {
    LockType.open => rust.FoundLock.open,
    LockType.password => rust.FoundLock.password,
    LockType.recipient => rust.FoundLock.recipient,
    LockType.timeLock => rust.FoundLock.timeLock,
    LockType.shares => rust.FoundLock.shares,
  };

  static EngineFailure mapError(rust.EngineError e) => switch (e) {
    rust.EngineError_NotFound() => const EngineFailure(EngineFailureKind.notFound),
    rust.EngineError_WrongKey() => const EngineFailure(EngineFailureKind.wrongKey),
    rust.EngineError_NotForYou() => const EngineFailure(EngineFailureKind.notForYou),
    rust.EngineError_Corrupted() => const EngineFailure(EngineFailureKind.corrupted),
    rust.EngineError_UnsupportedVersion(:final version) => EngineFailure(EngineFailureKind.unsupported, 'version $version'),
    rust.EngineError_CapacityExceeded(:final needed, :final available) => EngineFailure(EngineFailureKind.capacityExceeded, '$needed/$available'),
    rust.EngineError_Unsupported(:final feature) => EngineFailure(EngineFailureKind.unsupported, feature),
    rust.EngineError_InvalidInput(:final reason) => EngineFailure(EngineFailureKind.invalidInput, reason),
    rust.EngineError_UnreadableMedia() => const EngineFailure(EngineFailureKind.unreadable),
    rust.EngineError_TooLong(:final maxSeconds) => EngineFailure(EngineFailureKind.tooLong, '$maxSeconds'),
  };

  static T _sync<T>(T Function() body) {
    try {
      return body();
    } on rust.EngineError catch (e) {
      throw mapError(e);
    }
  }

  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on rust.EngineError catch (e) {
      throw mapError(e);
    }
  }
}
