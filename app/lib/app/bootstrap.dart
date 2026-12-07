import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
  List<VaultItem> vault = const [],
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
      settingsProvider.overrideWith(() => SettingsNotifier(s)),
    ],
    child: const PixelVaultApp(),
  );
}

/// Reads the vault and settings from [storage], then builds the app.
Future<Widget> loadApp({required EngineGateway engine, required VaultStorage storage, required MediaPort media}) async {
  final vault = await storage.readIndex();
  final settings = await storage.readSettings();
  return buildApp(engine: engine, storage: storage, media: media, vault: vault, settings: settings);
}
