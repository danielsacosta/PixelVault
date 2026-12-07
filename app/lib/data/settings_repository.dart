import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage.dart';

/// App-level flags, persisted through [VaultStorage].
class Settings {
  const Settings({this.onboardingDone = false});

  final bool onboardingDone;

  Map<String, Object> toJson() => {'onboardingDone': onboardingDone};

  static Settings fromJson(Map<String, dynamic> j) => Settings(onboardingDone: j['onboardingDone'] as bool? ?? false);
}

class SettingsNotifier extends Notifier<Settings> {
  SettingsNotifier([this._initial = const Settings()]);

  final Settings _initial;

  @override
  Settings build() => _initial;

  Future<void> completeOnboarding() {
    state = const Settings(onboardingDone: true);
    return ref.read(storageProvider).writeSettings(state);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);
