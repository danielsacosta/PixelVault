import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/demo_cover.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';

import '../helpers/harness.dart';

void main() {
  test('vault adds newest first, finds and marks opened', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final v = c.read(vaultProvider.notifier);
    final a = v.add(format: MediaFormat.image, lock: LockType.open, from: 'Tú', image: tinyImage());
    final b = v.add(format: MediaFormat.audio, lock: LockType.password, from: 'Ana', image: tinyImage());
    expect(c.read(vaultProvider).map((i) => i.id), [b.id, a.id]);
    expect(v.byId('nope'), isNull);
    v.markOpened(a.id);
    expect(v.byId(a.id)!.opened, isTrue);
    expect(v.byId(b.id)!.opened, isFalse);
  });

  test('settings complete onboarding', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(settingsProvider).onboardingDone, isFalse);
    c.read(settingsProvider.notifier).completeOnboarding();
    expect(c.read(settingsProvider).onboardingDone, isTrue);
  });

  test('demo cover is deterministic and well-formed', () {
    final a = demoCover(seed: 1), b = demoCover(seed: 1), c = demoCover(seed: 2);
    expect(a.rgba.length, a.width * a.height * 4);
    expect(a.rgba, b.rgba);
    expect(a.rgba, isNot(c.rgba));
  });
}
