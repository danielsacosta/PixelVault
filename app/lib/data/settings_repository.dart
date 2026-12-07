import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage.dart';

/// App-level flags and your display name, persisted through [VaultStorage].
class Settings {
  const Settings({this.onboardingDone = false, this.name = ''});

  final bool onboardingDone;

  /// The name your code and your secrets carry. Empty until you pick one.
  final String name;

  bool get hasName => name.isNotEmpty;

  Settings copyWith({bool? onboardingDone, String? name}) => Settings(onboardingDone: onboardingDone ?? this.onboardingDone, name: name ?? this.name);

  Map<String, Object> toJson() => {'onboardingDone': onboardingDone, 'name': name};

  static Settings fromJson(Map<String, dynamic> j) => Settings(onboardingDone: j['onboardingDone'] as bool? ?? false, name: j['name'] as String? ?? '');
}

class SettingsNotifier extends Notifier<Settings> {
  SettingsNotifier([this._initial = const Settings()]);

  final Settings _initial;

  @override
  Settings build() => _initial;

  Future<void> _save(Settings s) {
    state = s;
    return ref.read(storageProvider).writeSettings(s);
  }

  Future<void> completeOnboarding() => _save(state.copyWith(onboardingDone: true));

  /// Saves your display name, trimmed. Names are 1–40 UTF-8 bytes.
  Future<void> setName(String name) => _save(state.copyWith(name: name.trim()));
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);
