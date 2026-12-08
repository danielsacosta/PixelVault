import 'dart:typed_data';

/// Media families PixelVault hides secrets in.
enum MediaFormat { image, audio, video }

/// Lock kinds known to the format (see spec/03-engine.md).
enum LockType { open, password, recipient, timeLock, shares }

/// RGBA8 pixels, row-major.
class PvImage {
  const PvImage({required this.width, required this.height, required this.rgba});

  final int width;
  final int height;
  final Uint8List rgba;
}

/// The lock chosen when sealing. Only implemented locks are representable.
sealed class LockChoice {
  const LockChoice();
}

class OpenLock extends LockChoice {
  const OpenLock();
}

class PasswordLock extends LockChoice {
  const PasswordLock({required this.password, this.hint = ''});

  final String password;
  final String hint;
}

/// "Solo para": only the phone with this public key opens it.
class RecipientLock extends LockChoice {
  const RecipientLock({required this.public});

  final Uint8List public;
}

/// "Tiempo": opening takes [squarings] sequential steps (see [EngineGateway.timeLockSquarings]).
class TimeLock extends LockChoice {
  const TimeLock({required this.squarings});

  final int squarings;
}

/// What the opener brings: the answer ("Clave"), this phone's identity
/// ("Solo para") or the finished puzzle ("Tiempo").
class Unlock {
  const Unlock({this.password, this.identity, this.time});

  final String? password;
  final Uint8List? identity;
  final Uint8List? time;
}

/// What a "Tiempo" lock asks for: square from the start [squarings] times modulo [modulus].
class TimePuzzle {
  const TimePuzzle({required this.modulus, required this.squarings});

  final Uint8List modulus;
  final int squarings;
}

/// A picked audio clip: its length and a spectrogram to draw.
class AudioClip {
  const AudioClip({
    required this.rate,
    required this.channels,
    required this.frames,
    required this.durationMs,
    required this.spectrum,
    required this.columns,
    required this.rows,
  });

  final int rate;
  final int channels;
  final int frames;
  final int durationMs;

  /// [columns] × [rows] levels (0–255), column by column, low band first.
  final Uint8List spectrum;
  final int columns;
  final int rows;

  int level(int column, int row) => spectrum[column * rows + row];
}

/// A picked video: the size it will have once sealed, its length and a poster.
class VideoClip {
  const VideoClip({required this.width, required this.height, required this.frames, required this.durationMs, required this.hasAudio, required this.poster});

  final int width;
  final int height;
  final int frames;
  final int durationMs;
  final bool hasAudio;
  final PvImage poster;
}

/// Your identity when sealing: the keystore secret and your name.
class SealSender {
  const SealSender({required this.secret, required this.name});

  final Uint8List secret;
  final String name;
}

/// Who sent a secret. [verified] only when the engine proved it ("Solo para").
class SenderCard {
  const SenderCard({required this.public, required this.name, required this.verified});

  final Uint8List public;
  final String name;
  final bool verified;
}

/// What a connection code (QR) carries.
class ConnectionCard {
  const ConnectionCard({required this.public, required this.name});

  final Uint8List public;
  final String name;
}

/// A QR code: side length and row-major modules (1 = dark).
class QrMatrix {
  const QrMatrix({required this.size, required this.modules});

  final int size;
  final Uint8List modules;

  bool dark(int x, int y) => modules[y * size + x] == 1;
}

/// What a reveal returns: the message plus real numbers for the animation.
class RevealData {
  const RevealData({required this.message, required this.hint, required this.lock, required this.bitsRead, required this.bytesCorrected, this.sender});

  final String message;
  final String hint;
  final LockType lock;
  final int bitsRead;
  final int bytesCorrected;
  final SenderCard? sender;
}

class Inspection {
  const Inspection({required this.lock, required this.hint, this.time});

  final LockType lock;
  final String hint;

  /// What a "Tiempo" lock asks the opener to compute.
  final TimePuzzle? time;
}

/// Ways people send a photo (spec/03-engine.md § Qué sobrevive).
enum ShareChannel { whatsApp, telegram, instagram, direct }

/// What a channel does to the hidden message, measured by the engine.
enum ShareVerdict { survives, resized, compressed }

class ChannelSurvival {
  const ChannelSurvival(this.channel, this.verdict);

  final ShareChannel channel;
  final ShareVerdict verdict;
}

enum EngineFailureKind { notFound, wrongKey, notForYou, corrupted, capacityExceeded, unsupported, invalidInput, unreadable, tooLong }

/// Typed failure the UI can react to.
class EngineFailure implements Exception {
  const EngineFailure(this.kind, [this.detail = '']);

  final EngineFailureKind kind;
  final String detail;

  @override
  String toString() => 'EngineFailure($kind${detail.isEmpty ? '' : ': $detail'})';
}

/// The only door from Dart to the engine. Features depend on this interface,
/// never on the generated bridge, so widgets are testable with a fake.
abstract interface class EngineGateway {
  /// Message bytes (UTF-8) a [width]×[height] image holds with this lock,
  /// a hint of [hintBytes] and, when signing, a sender name of [senderNameBytes].
  int messageCapacity(int width, int height, LockType lock, {int hintBytes = 0, int? senderNameBytes});

  /// Hides [message]. With [sender] the secret carries your card; "Solo para" needs it.
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock, {SealSender? sender});
  Future<Inspection> inspectImage(PvImage image);

  /// [Unlock.password] opens "Clave", [Unlock.identity] (this phone's secret)
  /// "Solo para" and [Unlock.time] (the finished puzzle) "Tiempo".
  Future<RevealData> revealImage(PvImage image, Unlock unlock);

  /// A fresh identity secret for this phone, kept by the keystore.
  Uint8List identityNew();
  Uint8List identityPublic(Uint8List secret);

  /// The text your QR carries, and reading one back.
  String connectionCode(Uint8List public, String name);
  ConnectionCard parseConnectionCode(String code);

  /// 12 digits both phones show to check nobody swapped a key.
  String safetyCode(Uint8List a, Uint8List b);
  QrMatrix qrMatrix(String text);

  /// Decodes a picked photo and prepares it as a cover (oriented, ≤ 1280 px, whole 8×8 blocks).
  Future<PvImage> prepareCover(Uint8List file);

  /// Decodes a received file into its exact pixels, for reveal.
  Future<PvImage> decodeImage(Uint8List file);

  /// Lossless PNG: the file a sealed image is shared and stored as.
  Future<Uint8List> encodePng(PvImage image);

  /// Measured survival of the message in [sealed] on each sharing channel.
  Future<List<ChannelSurvival>> survival(PvImage sealed);

  /// A fresh random vault key, kept by the platform keystore.
  Uint8List vaultNewKey();

  /// Encrypts bytes for the on-device vault.
  Future<Uint8List> vaultSeal(Uint8List key, Uint8List plain);

  /// Decrypts a vault blob; another key fails with [EngineFailureKind.wrongKey].
  Future<Uint8List> vaultOpen(Uint8List key, Uint8List blob);

  /// Image, audio or video, told by the file's content; null if unreadable.
  MediaFormat? mediaKind(Uint8List file);

  /// Decodes a picked audio file (mp3, m4a, ogg, opus, flac, wav; at most 3 minutes).
  Future<AudioClip> audioInfo(Uint8List file);
  int audioMessageCapacity(AudioClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes});

  /// Hides [message] in an audio file; returns the sealed clip as WAV.
  Future<Uint8List> sealAudio(Uint8List file, String message, LockChoice lock, {SealSender? sender});
  Future<Inspection> inspectAudio(Uint8List file);
  Future<RevealData> revealAudio(Uint8List file, Unlock unlock);

  /// Whether the message survives each app's voice notes.
  Future<List<ChannelSurvival>> audioSurvival(Uint8List sealed);

  /// Reads a picked video (MP4 with H.264; at most 1 minute).
  Future<VideoClip> videoInfo(Uint8List file);
  int videoMessageCapacity(VideoClip clip, LockType lock, {int hintBytes = 0, int? senderNameBytes});

  /// Hides [message] in a video; returns the sealed MP4.
  Future<Uint8List> sealVideo(Uint8List file, String message, LockChoice lock, {SealSender? sender});
  Future<Inspection> inspectVideo(Uint8List file);
  Future<RevealData> revealVideo(Uint8List file, Unlock unlock);
  Future<List<ChannelSurvival>> videoSurvival(Uint8List sealed);

  /// Squarings that take about [seconds] on this phone (measured now).
  Future<int> timeLockSquarings(int seconds);

  /// Advances a "Tiempo" puzzle by [steps] squarings from [x] (the start when null).
  Future<Uint8List> timeLockStep(Uint8List modulus, Uint8List? x, int steps);
}
