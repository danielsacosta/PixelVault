// E2E with the real Rust engine. Run through tool/e2e.sh (Xvfb + Linux desktop):
//   tool/e2e.sh smoke   → launch + navigation only
//   tool/e2e.sh full    → every flow below
// Tiers and when to run them: .claude/skills/implement-skill/SKILL.md.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/engine/rust_engine.dart';
import 'package:pixelvault/src/rust/frb_generated.dart';

import 'robots/app_robot.dart';

const _tier = String.fromEnvironment('PV_E2E', defaultValue: 'full');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(RustLib.init);

  Future<AppRobot> launch(WidgetTester t, {bool onboardingDone = true}) async {
    await t.pumpWidget(buildApp(engine: const RustEngine(), onboardingDone: onboardingDone));
    final r = AppRobot(t);
    await r.waitFor(onboardingDone ? PvKeys.home : PvKeys.onboarding);
    return r;
  }

  testWidgets('smoke: onboarding → home → vault', (t) async {
    final r = await launch(t, onboardingDone: false);
    await r.tap(PvKeys.onboardingSkip);
    await r.tap(PvKeys.homeVault);
    await r.waitFor(PvKeys.vaultEmpty);
  });

  testWidgets('hide + reveal, open lock, real engine', (t) async {
    final r = await launch(t);
    await r.hideImage('hola desde rust');
    await r.openNewest();
    await r.revealAll();
    r.seesText('hola desde rust');
  }, skip: _tier == 'smoke');

  testWidgets('hide + reveal with password, wrong key first', (t) async {
    final r = await launch(t);
    await r.hideImage('clave secreta', password: 'michi', hint: 'mi gato');
    await r.openNewest();
    await r.waitFor(PvKeys.revealKey);
    r.seesText('Pista: mi gato');
    await r.unlock('perro');
    await r.waitFor(PvKeys.revealError);
    await r.unlock('michi');
    await r.revealAll();
    r.seesText('clave secreta');
  }, skip: _tier == 'smoke');
}
