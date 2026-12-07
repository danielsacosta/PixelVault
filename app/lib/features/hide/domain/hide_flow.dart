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
  LockOption(LockType.timeLock, 'Tiempo', 'Se abre después de horas · pronto', available: false),
  LockOption(LockType.shares, 'Partes', 'Tus amigos deben juntarse · pronto', available: false),
];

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
  });

  final MediaFormat format;

  /// Message bytes (UTF-8) the chosen photo carries with each lock, before
  /// the hint; null until a photo is chosen.
  final Map<LockType, int>? capacities;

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

  /// Chosen connection for "Solo para".
  final Recipient? recipient;

  LockOption get lock => lockOptions[lockIndex];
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

  LockChoice get lockChoice => switch (lock.type) {
    LockType.password => PasswordLock(password: password, hint: hint),
    LockType.recipient => RecipientLock(public: recipient!.public),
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
