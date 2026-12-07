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
    required this.capacity,
    this.step = HideStep.message,
    this.message = '',
    this.lockIndex = 0,
    this.password = '',
    this.hint = '',
    this.busy = false,
    this.error,
    this.resultId,
  });

  final MediaFormat format;
  final int capacity;
  final HideStep step;
  final String message;
  final int lockIndex;
  final String password;
  final String hint;
  final bool busy;
  final String? error;
  final String? resultId;

  LockOption get lock => lockOptions[lockIndex];
  int get remaining => capacity - message.length;

  bool get canAdvance => switch (step) {
    HideStep.message => message.trim().isNotEmpty && remaining >= 0,
    HideStep.lock => lock.available && (lock.type != LockType.password || password.isNotEmpty),
    HideStep.seal || HideStep.done => false,
  };

  LockChoice get lockChoice => lock.type == LockType.password ? PasswordLock(password: password, hint: hint) : const OpenLock();

  HideState copyWith({
    HideStep? step,
    String? message,
    int? lockIndex,
    String? password,
    String? hint,
    bool? busy,
    String? error,
    bool clearError = false,
    String? resultId,
  }) => HideState(
    format: format,
    capacity: capacity,
    step: step ?? this.step,
    message: message ?? this.message,
    lockIndex: lockIndex ?? this.lockIndex,
    password: password ?? this.password,
    hint: hint ?? this.hint,
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    resultId: resultId ?? this.resultId,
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
