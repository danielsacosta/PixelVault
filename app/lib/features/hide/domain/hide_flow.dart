import 'dart:convert';
import 'dart:typed_data';

import '../../../engine/engine_gateway.dart';

/// The three gestures of "Esconder" plus the result.
enum HideStep { message, lock, seal, done }

/// A lock in the carousel. Unavailable locks are shown but cannot be chosen yet.
class LockOption {
  const LockOption(this.type, this.name, this.summary, {required this.available});

  final LockType type;
  final String name;
  final String summary;
  final bool available;
}

const lockOptions = [
  LockOption(LockType.open, 'Libre', 'Cualquiera lo abre', available: true),
  LockOption(LockType.password, 'Clave', 'Una pista y una respuesta', available: true),
  LockOption(LockType.recipient, 'Solo para', 'Solo su celular lo abre', available: true),
  LockOption(LockType.timeLock, 'Tiempo', 'Abrirlo toma el tiempo que elijas', available: true),
  LockOption(LockType.shares, 'Partes', 'Tus amigos deben juntarse · pronto', available: false),
];

/// How long opening a "Tiempo" secret takes, on a phone like yours.
class TimeOption {
  const TimeOption(this.label, this.seconds);

  final String label;
  final int seconds;
}

const timeOptions = [TimeOption('1 minuto', 60), TimeOption('1 hora', 3600), TimeOption('1 día', 86400), TimeOption('1 semana', 604800)];

/// E2E runs (`--dart-define=PV_FAST_TIME=true`) wait a second per minute.
const fastTime = bool.fromEnvironment('PV_FAST_TIME');

/// Seconds of work [o] asks for (see [fastTime]).
int workSeconds(TimeOption o, {bool fast = fastTime}) => fast ? (o.seconds ~/ 60).clamp(1, o.seconds) : o.seconds;

/// The words that change with the file: "la foto", "el audio", "el video".
extension FormatWords on MediaFormat {
  String get noun => switch (this) {
    MediaFormat.image => 'foto',
    MediaFormat.audio => 'audio',
    MediaFormat.video => 'video',
  };

  String get the => this == MediaFormat.image ? 'la $noun' : 'el $noun';

  /// "de la foto", "del audio".
  String get ofThe => this == MediaFormat.image ? 'de la $noun' : 'del $noun';

  /// What the loader says while the picked file is opened.
  String get preparing => this == MediaFormat.image ? 'Preparando la foto' : 'Leyendo $the';

  /// "Elegir foto", "Cambiar audio".
  String pickLabel({required bool chosen}) => '${chosen ? 'Cambiar' : 'Elegir'} $noun';

  /// Why a file could not be used as a cover.
  String unreadable() => 'No podemos abrir ${this == MediaFormat.image ? 'esa' : 'ese'} $noun. Prueba con ${this == MediaFormat.image ? 'otra' : 'otro'}.';

  /// A clip longer than the engine takes.
  String tooLong(String maxSeconds) => this == MediaFormat.image
      ? unreadable()
      : 'Ese $noun dura más de ${maxSeconds == '60' ? '1 minuto' : '${(int.tryParse(maxSeconds) ?? 0) ~/ 60} minutos'}. Recórtalo y vuelve a intentar.';

  /// After sealing: it looks (or sounds) the same.
  String get sameAsBefore => this == MediaFormat.audio ? 'Suena igual que antes' : 'Se ve igual que antes';

  /// Where it does not survive, send it as a file.
  String get sendAsFile => 'Donde no sobrevive, ${this == MediaFormat.image ? 'mándala' : 'mándalo'} como archivo.';
}

/// Who a "Solo para" secret is for.
class Recipient {
  const Recipient({required this.id, required this.name, required this.public});

  final String id;
  final String name;
  final Uint8List public;
}

/// Immutable state of the hide flow. All rules live here and are unit-tested.
class HideState {
  const HideState({
    required this.format,
    this.capacities,
    this.preview,
    this.step = HideStep.message,
    this.message = '',
    this.lockIndex = 0,
    this.password = '',
    this.hint = '',
    this.busy = false,
    this.error,
    this.resultId,
    this.result,
    this.survival,
    this.notice,
    this.recipient,
    this.clip,
    this.timeIndex = 1,
    this.plan,
    this.frames = const [],
    this.mediaWidth = 0,
    this.mediaHeight = 0,
  });

  final MediaFormat format;

  /// Message bytes (UTF-8) the chosen photo carries with each lock, before
  /// the hint; null until a photo is chosen.
  final Map<LockType, int>? capacities;

  /// PNG of the prepared cover (or a video's first frame), to show what will be sealed.
  final Uint8List? preview;

  /// The chosen audio clip: its spectrogram stands in for the photo.
  final AudioClip? clip;

  /// The exact bits the seal writes and where, once the seal step is open.
  final SealPlan? plan;

  /// A video's first frames (PNG), for its film strip.
  final List<Uint8List> frames;

  /// Pixel size of the photo, or of the video as sealed.
  final int mediaWidth;
  final int mediaHeight;

  /// Chosen duration for "Tiempo" ([timeOptions]).
  final int timeIndex;
  final HideStep step;
  final String message;
  final int lockIndex;
  final String password;
  final String hint;
  final bool busy;
  final String? error;
  final String? resultId;

  /// The sealed file (PNG), once sealed.
  final Uint8List? result;

  /// Measured survival per channel; null while it is being measured.
  final List<ChannelSurvival>? survival;

  /// Short confirmation after an action (saved).
  final String? notice;

  /// Chosen connection for "Solo para".
  final Recipient? recipient;

  LockOption get lock => lockOptions[lockIndex];
  TimeOption get time => timeOptions[timeIndex];

  /// A file is chosen (a photo, an audio or a video).
  bool get hasPhoto => capacities != null;

  /// Bytes the message takes: capacity is counted in UTF-8, like the engine.
  int get messageBytes => utf8.encode(message).length;

  /// Room for the message with the current lock (and its hint).
  int get capacity => (capacities?[lock.type] ?? 0) - (lock.type == LockType.password ? utf8.encode(hint).length : 0);
  int get remaining => capacity - messageBytes;

  bool get canAdvance => switch (step) {
    HideStep.message => hasPhoto && message.trim().isNotEmpty && remaining >= 0,
    HideStep.lock =>
      lock.available &&
          remaining >= 0 &&
          switch (lock.type) {
            LockType.password => password.isNotEmpty,
            LockType.recipient => recipient != null,
            _ => true,
          },
    HideStep.seal || HideStep.done => false,
  };

  /// The lock to seal with. "Tiempo" needs this phone's speed: [squarings].
  LockChoice lockChoice({int squarings = 0}) => switch (lock.type) {
    LockType.password => PasswordLock(password: password, hint: hint),
    LockType.recipient => RecipientLock(public: recipient!.public),
    LockType.timeLock => TimeLock(squarings: squarings),
    _ => const OpenLock(),
  };

  HideState copyWith({
    Map<LockType, int>? capacities,
    Uint8List? preview,
    HideStep? step,
    String? message,
    int? lockIndex,
    String? password,
    String? hint,
    bool? busy,
    String? error,
    bool clearError = false,
    String? resultId,
    Uint8List? result,
    List<ChannelSurvival>? survival,
    String? notice,
    Recipient? recipient,
    AudioClip? clip,
    int? timeIndex,
    SealPlan? plan,
    List<Uint8List>? frames,
    int? mediaWidth,
    int? mediaHeight,
  }) => HideState(
    format: format,
    capacities: capacities ?? this.capacities,
    preview: preview ?? this.preview,
    step: step ?? this.step,
    message: message ?? this.message,
    lockIndex: lockIndex ?? this.lockIndex,
    password: password ?? this.password,
    hint: hint ?? this.hint,
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    resultId: resultId ?? this.resultId,
    result: result ?? this.result,
    survival: survival ?? this.survival,
    notice: notice ?? this.notice,
    recipient: recipient ?? this.recipient,
    clip: clip ?? this.clip,
    timeIndex: timeIndex ?? this.timeIndex,
    plan: plan ?? this.plan,
    frames: frames ?? this.frames,
    mediaWidth: mediaWidth ?? this.mediaWidth,
    mediaHeight: mediaHeight ?? this.mediaHeight,
  );

  HideState next() {
    if (!canAdvance) return this;
    return copyWith(step: HideStep.values[step.index + 1], clearError: true);
  }

  HideState rotateLock(int delta) {
    final n = lockOptions.length;
    return copyWith(lockIndex: ((lockIndex + delta) % n + n) % n);
  }
}
