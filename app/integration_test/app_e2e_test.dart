// E2E with the real Rust engine and the real encrypted vault on disk. Run
// through tool/e2e.sh (Xvfb + Linux desktop):
//   tool/e2e.sh smoke   → launch + navigation only
//   tool/e2e.sh full    → every flow below
// Pickers and share sheets are the only stand-ins (MemoryMediaPort): there
// is no gallery on a virtual display. Tiers: .claude/skills/implement-skill/SKILL.md.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/encrypted_storage.dart';
import 'package:pixelvault/data/key_store.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/engine/rust_engine.dart';
import 'package:pixelvault/src/rust/frb_generated.dart';

import 'robots/app_robot.dart';
import 'support/photo.dart';

const _tier = String.fromEnvironment('PV_E2E', defaultValue: 'full');
const _engine = RustEngine();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Uint8List photo;
  late Directory root;
  late KeyStore keys;

  setUpAll(() async {
    await RustLib.init();
    photo = await _engine.encodePng(landscape());
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pv_e2e_');
    keys = MemoryKeyStore();
  });

  tearDown(() => root.delete(recursive: true));

  /// Launches the app like `main.dart` does: real engine, encrypted vault in
  /// [root], everything loaded from disk before the first frame.
  Future<AppRobot> launch(WidgetTester t, {MemoryMediaPort? media, bool onboardingDone = true}) async {
    final storage = await EncryptedStorage.open(root: root, engine: _engine, keys: keys);
    if (onboardingDone) await storage.writeSettings(const Settings(onboardingDone: true));
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(await loadApp(engine: _engine, storage: storage, media: media ?? MemoryMediaPort()));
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

  testWidgets('hide in a real photo + reveal, open lock', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.hideImage('hola desde rust');
    await r.openNewest();
    await r.revealAll();
    r.seesText('hola desde rust');
  }, skip: _tier == 'smoke');

  testWidgets('hide + reveal with password, wrong key first', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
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

  testWidgets('measured survival, then the shared PNG opens on the other side', (t) async {
    final sender = MemoryMediaPort(picks: [photo]);
    final r = await launch(t, media: sender);
    await r.hideImage('nos vemos el sábado', password: 'parche', hint: 'el grupo');
    await r.waitFor(PvKeys.survival('direct'));
    r.seesText('Sobrevive como foto', times: 2); // WhatsApp and Telegram, measured by the engine
    r.seesText('La achica: mándala como archivo'); // Instagram shrinks to 1080 px
    await r.tap(PvKeys.sealedShare);
    final shared = sender.shared.single.$2;

    // A fresh phone: empty vault, the file arrives from a chat app.
    await root.delete(recursive: true);
    root = await Directory.systemTemp.createTemp('pv_e2e_');
    keys = MemoryKeyStore();
    final receiver = MemoryMediaPort();
    final r2 = await launch(t, media: receiver);
    receiver.receive(shared);
    await r2.waitFor(PvKeys.revealKey);
    r2.seesText('Pista: el grupo');
    await r2.unlock('parche');
    await r2.revealAll();
    r2.seesText('nos vemos el sábado');
  }, skip: _tier == 'smoke');

  testWidgets('the encrypted vault survives a restart', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.hideImage('sigue aquí');
    await r.tap(PvKeys.sealedHome);

    final again = await launch(t);
    await again.tap(PvKeys.homeVault);
    await again.tap(PvKeys.vaultItem(0));
    await again.revealAll();
    again.seesText('sigue aquí');
  }, skip: _tier == 'smoke');

  testWidgets('Revelar: a photo without secret is turned away', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.tap(PvKeys.homeReveal);
    await r.waitFor(PvKeys.inboxError);
    r.seesText('Este archivo no guarda ningún secreto.');
  }, skip: _tier == 'smoke');
}
