import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/engine/fake_engine.dart';

import '../helpers/harness.dart';

void main() {
  testWidgets('onboarding: next ×3 then start opens hide', (t) async {
    await pumpPixelVault(t, onboardingDone: false);
    expect(find.byKey(PvKeys.onboarding), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tapKey(PvKeys.onboardingNext);
    }
    await t.tapKey(PvKeys.onboardingStart);
    expect(find.byKey(PvKeys.hide), findsOneWidget);
  });

  testWidgets('onboarding: skip goes home', (t) async {
    await pumpPixelVault(t, onboardingDone: false);
    await t.tapKey(PvKeys.onboardingSkip);
    expect(find.byKey(PvKeys.home), findsOneWidget);
  });

  testWidgets('hide with password, then reveal it from the vault', (t) async {
    final engine = await pumpPixelVault(t);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    expect(find.byKey(PvKeys.hide), findsOneWidget);

    await t.typeKey(PvKeys.hideMessage, 'nos vemos a las 8');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.lockNext);
    expect(find.text('Clave'), findsOneWidget);
    await t.typeKey(PvKeys.lockHint, 'mi gato');
    await t.typeKey(PvKeys.lockPassword, 'michi');
    await t.tapKey(PvKeys.hideNext);
    await t.hold(PvKeys.sealHold, seconds: 8);
    expect(find.byKey(PvKeys.sealed), findsOneWidget);
    expect(engine.sealCalls, 1);

    await t.tapKey(PvKeys.sealedHome);
    await t.tapKey(PvKeys.homeVault);
    await t.tapKey(PvKeys.vaultItem(0));
    expect(find.text('Pista: mi gato'), findsOneWidget);

    await t.typeKey(PvKeys.revealKey, 'perro');
    await t.tapKey(PvKeys.revealKeySubmit);
    expect(find.text('Esa no es la clave.'), findsOneWidget);

    await t.typeKey(PvKeys.revealKey, 'michi');
    await t.tapKey(PvKeys.revealKeySubmit);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('nos vemos a las 8'), findsOneWidget);
    expect(find.byKey(PvKeys.revealReplay), findsOneWidget);
  });

  testWidgets('message over capacity blocks next', (t) async {
    await pumpPixelVault(t, engine: FakeEngine(capacity: 4));
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.typeKey(PvKeys.hideMessage, 'demasiado');
    expect(find.text('Te quedan -5 letras'), findsOneWidget);
    await t.tapKey(PvKeys.hideNext);
    expect(find.byKey(PvKeys.hideMessage), findsOneWidget);
  });

  testWidgets('empty vault and coming soon screens', (t) async {
    await pumpPixelVault(t);
    await t.tapKey(PvKeys.homeVault);
    expect(find.byKey(PvKeys.vaultEmpty), findsOneWidget);
    await t.tapKey(PvKeys.back);
    await t.tapKey(PvKeys.homeConnect);
    expect(find.byKey(PvKeys.comingSoon), findsOneWidget);
  });
}
