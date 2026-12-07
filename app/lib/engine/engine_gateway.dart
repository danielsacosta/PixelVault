import 'dart:typed_data';

/// Media families PixelVault hides secrets in.
enum MediaFormat { image, audio, video }

/// Lock kinds known to the format (see spec/06-data-format.md).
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

/// What a reveal returns: the message plus real numbers for the animation.
class RevealData {
  const RevealData({required this.message, required this.hint, required this.lock, required this.bitsRead, required this.bytesCorrected});

  final String message;
  final String hint;
  final LockType lock;
  final int bitsRead;
  final int bytesCorrected;
}

class Inspection {
  const Inspection({required this.lock, required this.hint});

  final LockType lock;
  final String hint;
}

enum EngineFailureKind { notFound, wrongKey, corrupted, capacityExceeded, unsupported, invalidInput }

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
  int capacityImage(int width, int height);
  Future<PvImage> sealImage(PvImage cover, String message, LockChoice lock);
  Future<Inspection> inspectImage(PvImage image);
  Future<RevealData> revealImage(PvImage image, {String? password});
}
