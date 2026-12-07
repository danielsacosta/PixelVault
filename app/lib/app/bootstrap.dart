import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/code_scanner.dart';
import '../data/connections_repository.dart';
import '../data/identity.dart';
import '../data/key_store.dart';
import '../data/media_port.dart';
import '../data/settings_repository.dart';
import '../data/storage.dart';
import '../data/vault_repository.dart';
import '../engine/engine_gateway.dart';
import '../engine/engine_provider.dart';
import 'app.dart';

/// Single composition root, shared by `main.dart`, widget tests and E2E.
Widget buildApp({
  required EngineGateway engine,
  VaultStorage? storage,
  MediaPort? media,
  required Identity identity,
  CodeScanner? scanner,
  List<VaultItem> vault = const [],
  List<Connection> connections = const [],
  Settings? settings,
  bool onboardingDone = false,
}) {
  final s = settings ?? Settings(onboardingDone: onboardingDone);
  return ProviderScope(
    overrides: [
      engineProvider.overrideWithValue(engine),
      storageProvider.overrideWithValue(storage ?? MemoryStorage()),
      mediaPortProvider.overrideWithValue(media ?? MemoryMediaPort()),
      vaultSeedProvider.overrideWithValue(vault),
      identityProvider.overrideWithValue(identity),
      connectionsSeedProvider.overrideWithValue(connections),
      codeScannerProvider.overrideWithValue(scanner ?? MemoryCodeScanner()),
      settingsProvider.overrideWith(() => SettingsNotifier(s)),
    ],
    child: const PixelVaultApp(),
  );
}

/// Reads the identity, vault, connections and settings, then builds the app.
Future<Widget> loadApp({
  required EngineGateway engine,
  required VaultStorage storage,
  required MediaPort media,
  required KeyStore keys,
  CodeScanner? scanner,
}) async {
  final identity = await loadIdentity(engine: engine, keys: keys);
  return buildApp(
    engine: engine,
    storage: storage,
    media: media,
    identity: identity,
    scanner: scanner,
    vault: await storage.readIndex(),
    connections: await storage.readConnections(),
    settings: await storage.readSettings(),
  );
}
