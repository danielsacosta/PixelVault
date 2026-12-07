import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings_repository.dart';
import '../engine/engine_gateway.dart';
import '../engine/engine_provider.dart';
import 'app.dart';

/// Single composition root, shared by `main.dart`, widget tests and E2E.
Widget buildApp({required EngineGateway engine, bool onboardingDone = false}) {
  return ProviderScope(
    overrides: [
      engineProvider.overrideWithValue(engine),
      settingsProvider.overrideWith(() => SettingsNotifier(Settings(onboardingDone: onboardingDone))),
    ],
    child: const PixelVaultApp(),
  );
}
