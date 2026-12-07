import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/engine_gateway.dart';
import 'key_store.dart';

/// This phone's X25519 identity. The secret lives in the keystore; the public
/// key is what connections save. Made once, on first launch.
class Identity {
  const Identity({required this.secret, required this.public});

  final Uint8List secret;
  final Uint8List public;
}

/// Reads the identity from [keys], creating it the first time.
Future<Identity> loadIdentity({required EngineGateway engine, required KeyStore keys}) async {
  var secret = await keys.read(KeyName.identity);
  if (secret == null) {
    secret = engine.identityNew();
    await keys.write(KeyName.identity, secret);
  }
  return Identity(secret: secret, public: engine.identityPublic(secret));
}

/// Overridden in `buildApp`.
final identityProvider = Provider<Identity>((ref) => throw UnimplementedError('identity is provided by buildApp'));

/// Same bytes, regardless of list type.
bool sameKey(Uint8List? a, Uint8List? b) {
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
