// E2E with the real Rust engine and the real encrypted vault on disk. Run
// on the Android device in Actions (spec/07-testing.md#android):
//   tool/device.sh send "e2e:smoke"   → launch + navigation only
//   tool/device.sh send "e2e:full"    → every flow below
// Pickers and share sheets are the only stand-ins (MemoryMediaPort): each story
// controls its own files. The real pickers are covered by app/maestro. Tiers:
// .claude/skills/implement-skill/SKILL.md.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/code_scanner.dart';
import 'package:pixelvault/data/encrypted_storage.dart';
import 'package:pixelvault/data/identity.dart';
import 'package:pixelvault/data/key_store.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/rust_engine.dart';
import 'package:pixelvault/src/rust/frb_generated.dart';

import 'robots/app_robot.dart';
import 'support/audio.dart';
import 'support/photo.dart';
import 'support/video.dart';

const _tier = String.fromEnvironment('PV_E2E', defaultValue: 'full');

/// Only tests whose name contains this (`flutter drive` has no --plain-name).
const _only = String.fromEnvironment('PV_E2E_ONLY');

/// A test of the `full` tier, or of both tiers with [smoke].
void e2e(String name, WidgetTesterCallback body, {bool smoke = false}) =>
    testWidgets(name, body, skip: (!smoke && _tier == 'smoke') || (_only.isNotEmpty && !name.contains(_only)));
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
  Future<AppRobot> launch(WidgetTester t, {MemoryMediaPort? media, MemoryCodeScanner? scanner, bool onboardingDone = true, String name = ''}) async {
    final storage = await EncryptedStorage.open(root: root, engine: _engine, keys: keys);
    if (onboardingDone) await storage.writeSettings(Settings(onboardingDone: true, name: name));
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      await loadApp(engine: _engine, storage: storage, media: media ?? MemoryMediaPort(), keys: keys, scanner: scanner ?? MemoryCodeScanner()),
    );
    final r = AppRobot(t);
    await r.waitFor(onboardingDone ? PvKeys.home : PvKeys.onboarding);
    return r;
  }

  e2e('smoke: onboarding → home → vault', smoke: true, (t) async {
    final r = await launch(t, onboardingDone: false);
    await r.tap(PvKeys.onboardingSkip);
    await r.tap(PvKeys.homeVault);
    await r.waitFor(PvKeys.vaultEmpty);
  });

  e2e('hide in a real photo + reveal, open lock', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.hideImage('hola desde rust');
    await r.openNewest();
    await r.revealAll();
    r.seesText('hola desde rust');
  });

  e2e('hide + reveal with password, wrong key first', (t) async {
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
  });

  e2e('measured survival, then the shared PNG opens on the other side', (t) async {
    final sender = MemoryMediaPort(picks: [photo]);
    final r = await launch(t, media: sender);
    await r.hideImage('nos vemos el sábado', password: 'parche', hint: 'el grupo');
    await r.waitFor(PvKeys.survival('direct'));
    r.seesText('Sobrevive', times: 2); // WhatsApp and Telegram, measured by the engine
    r.seesText('La achica'); // Instagram shrinks to 1080 px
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
  });

  e2e('the encrypted vault survives a restart', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.hideImage('sigue aquí');
    await r.tap(PvKeys.sealedHome);

    final again = await launch(t);
    await again.tap(PvKeys.homeVault);
    await again.tap(PvKeys.vaultItem(0));
    await again.revealAll();
    again.seesText('sigue aquí');
  });

  e2e('Revelar: a photo without secret is turned away', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.tap(PvKeys.homeReveal);
    await r.waitFor(PvKeys.inboxError);
    r.seesText('Este archivo no guarda ningún secreto.');
  });

  e2e('Conectar: name, QR, scan a friend, a foreign code is refused', (t) async {
    final scanner = MemoryCodeScanner();
    final r = await launch(t, scanner: scanner);
    await r.tap(PvKeys.homeConnect);
    await r.type(PvKeys.connectName, 'Ana');
    await r.tap(PvKeys.connectNameSave);
    await r.waitFor(PvKeys.connectQr);

    await r.scan(scanner, 'https://example.com/qr');
    r.seesText('Ese código no es de PixelVault.');
    final bea = _engine.identityPublic(_engine.identityNew());
    await r.scan(scanner, _engine.connectionCode(bea, 'Bea'));
    r.seesText('Listo: ya puedes mandarle secretos a Bea. Que escanee tu código también.');
    await r.waitFor(PvKeys.connectItem(0));
  });

  e2e('Solo para: only Bea opens it, sees it is from Ana, and accepts her', (t) async {
    // Bea's phone exists first: her identity lives in her keystore.
    final beaRoot = await Directory.systemTemp.createTemp('pv_e2e_bea_');
    final beaKeys = MemoryKeyStore();
    final beaPublic = (await loadIdentity(engine: _engine, keys: beaKeys)).public;

    // Ana scans Bea's code and seals a secret only for her.
    final scanner = MemoryCodeScanner();
    final ana = MemoryMediaPort(picks: [photo]);
    final r = await launch(t, media: ana, scanner: scanner, name: 'Ana');
    await r.tap(PvKeys.homeConnect);
    await r.scan(scanner, _engine.connectionCode(beaPublic, 'Bea'));
    await r.tap(PvKeys.connectSend(0));
    await r.sealForConnection('solo para tus ojos');
    r.seesText('Solo el celular de Bea puede abrirlo. Ya está en tu bóveda.');
    await r.tap(PvKeys.sealedShare);
    final shared = ana.shared.single.$2;

    // A third phone cannot open it.
    await root.delete(recursive: true);
    root = await Directory.systemTemp.createTemp('pv_e2e_');
    keys = MemoryKeyStore();
    final stranger = MemoryMediaPort(picks: [shared]);
    final r2 = await launch(t, media: stranger);
    await r2.tap(PvKeys.homeReveal);
    await r2.waitForText('Este secreto es para otra persona.');

    // Bea's phone opens it, proves it came from Ana, and offers to connect.
    await root.delete(recursive: true);
    root = beaRoot;
    keys = beaKeys;
    final bea = MemoryMediaPort();
    final r3 = await launch(t, media: bea, name: 'Bea');
    bea.receive(shared);
    await r3.waitForText('De Ana'); // once the engine has checked the sender
    r3.seesText('Verificado');
    await r3.revealAll();
    r3.seesText('solo para tus ojos');
    await r3.tap(PvKeys.revealRequest);
    await r3.waitFor(PvKeys.requestSafety);
    await r3.tap(PvKeys.requestAccept);
    await r3.waitGone(PvKeys.request);
    await r3.waitGone(PvKeys.revealRequest); // answered: the banner goes away
    await r3.tap(PvKeys.back);
    await r3.tap(PvKeys.homeConnect);
    await r3.waitFor(PvKeys.connectItem(0));
    r3.seesText('Ana', times: 1);
  });

  e2e('audio: hide in a real WAV with a key, then it opens on another phone', (t) async {
    final sender = MemoryMediaPort(picks: [song()]);
    final r = await launch(t, media: sender);
    await r.hide(MediaFormat.audio, 'suena igual', password: 'nota', hint: 'la clave');
    await r.waitFor(PvKeys.survival('direct'), timeout: const Duration(seconds: 90));
    r.seesText('Llega intacto');
    await r.tap(PvKeys.sealedShare);
    expect(sender.shared.single.$1, endsWith('.wav'));
    final shared = sender.shared.single.$2;

    await root.delete(recursive: true);
    root = await Directory.systemTemp.createTemp('pv_e2e_');
    keys = MemoryKeyStore();
    final receiver = MemoryMediaPort();
    final r2 = await launch(t, media: receiver);
    receiver.receive(shared);
    await r2.waitFor(PvKeys.revealKey, timeout: const Duration(seconds: 60));
    r2.seesText('Pista: la clave');
    await r2.unlock('nota');
    await r2.revealAll();
    r2.seesText('suena igual');
  });

  e2e('video: hide in a real MP4 (H.264 with B-frames, rotated), then reveal it', (t) async {
    final video = foreignVideo;
    final sender = MemoryMediaPort(picks: [video]);
    final r = await launch(t, media: sender);
    await r.hide(MediaFormat.video, 'se ve igual');
    // Wait for "qué sobrevive": when it lands the page grows, and a tap aimed
    // just before would miss the button.
    await r.waitForText('Llega intacto', timeout: const Duration(seconds: 60));
    await r.tap(PvKeys.sealedShare);
    expect(sender.shared.single.$1, endsWith('.mp4'));
    expect(_engine.mediaKind(sender.shared.single.$2), MediaFormat.video);
    await r.openNewest();
    await r.revealAll();
    r.seesText('se ve igual');
  });

  e2e('Tiempo: sealed for a minute, opens after the work (fast: a second)', (t) async {
    final r = await launch(t, media: MemoryMediaPort(picks: [photo]));
    await r.hide(MediaFormat.image, 'valió la espera', time: 0);
    await r.openNewest();
    await r.waitFor(PvKeys.revealTime);
    await r.waitGone(PvKeys.revealTime, timeout: const Duration(seconds: 60));
    await r.revealAll();
    r.seesText('valió la espera');
  });
}
