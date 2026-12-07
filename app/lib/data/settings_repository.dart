import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App-level flags. In memory for now; persisted in M2 behind the same API.
class Settings {
  const Settings({this.onboardingDone = false});

  final bool onboardingDone;
}

class SettingsNotifier extends Notifier<Settings> {
  SettingsNotifier([this._initial = const Settings()]);

  final Settings _initial;

  @override
  Settings build() => _initial;

  void completeOnboarding() => state = const Settings(onboardingDone: true);
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);
