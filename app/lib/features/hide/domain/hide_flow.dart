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
  LockOption(LockType.recipient, 'Solo para', 'Solo su celular lo abre · pronto', available: false),
  LockOption(LockType.timeLock, 'Tiempo', 'Se abre después de horas · pronto', available: false),
  LockOption(LockType.shares, 'Partes', 'Tus amigos deben juntarse · pronto', available: false),
];

/// Immutable state of the hide flow. All rules live here and are unit-tested.
class HideState {
  const HideState({
    required this.format,
    this.capacity,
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
  });

  final MediaFormat format;

  /// Message bytes the chosen photo can carry; null until a photo is chosen.
  final int? capacity;

  /// PNG of the prepared cover, to show what will be sealed.
  final Uint8List? preview;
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

  LockOption get lock => lockOptions[lockIndex];
  bool get hasPhoto => capacity != null;
  int get remaining => (capacity ?? 0) - message.length;

  bool get canAdvance => switch (step) {
    HideStep.message => hasPhoto && message.trim().isNotEmpty && remaining >= 0,
    HideStep.lock => lock.available && (lock.type != LockType.password || password.isNotEmpty),
    HideStep.seal || HideStep.done => false,
  };

  LockChoice get lockChoice => lock.type == LockType.password ? PasswordLock(password: password, hint: hint) : const OpenLock();

  HideState copyWith({
    int? capacity,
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
  }) => HideState(
    format: format,
    capacity: capacity ?? this.capacity,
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
