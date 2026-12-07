import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/key_store.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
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

  testWidgets('onboarding: skip goes home and is remembered', (t) async {
    final storage = MemoryStorage();
    await pumpPixelVault(t, onboardingDone: false, storage: storage);
    await t.tapKey(PvKeys.onboardingSkip);
    expect(find.byKey(PvKeys.home), findsOneWidget);
    expect((await storage.readSettings()).onboardingDone, isTrue);
  });

  testWidgets('hide in your photo with password, then reveal it from the vault', (t) async {
    final media = MemoryMediaPort(picks: [FakeEngine.photo()]);
    final engine = await pumpPixelVault(t, media: media);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    expect(find.byKey(PvKeys.hide), findsOneWidget);
    expect(find.text('Toca el recuadro para elegir la foto.'), findsOneWidget);

    await t.typeKey(PvKeys.hideMessage, 'nos vemos a las 8');
    await t.tapKey(PvKeys.hideNext);
    expect(find.byKey(PvKeys.hideMessage), findsOneWidget, reason: 'no photo yet: cannot advance');
    await t.tapKey(PvKeys.hidePick);
    expect(find.text('Te quedan 352 letras'), findsOneWidget);
    expect(find.text('Cambiar foto'), findsOneWidget);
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
    expect(find.text('Tu secreto'), findsOneWidget);

    await t.typeKey(PvKeys.revealKey, 'perro');
    await t.tapKey(PvKeys.revealKeySubmit);
    expect(find.text('Esa no es la clave.'), findsOneWidget);

    await t.typeKey(PvKeys.revealKey, 'michi');
    await t.tapKey(PvKeys.revealKeySubmit);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('nos vemos a las 8'), findsOneWidget);
    expect(find.byKey(PvKeys.revealReplay), findsOneWidget);
  });

  testWidgets('sealed: what survives, share and save the PNG', (t) async {
    final media = MemoryMediaPort(picks: [FakeEngine.photo()]);
    await pumpPixelVault(t, media: media);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'sorpresa');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.hideNext);
    await t.hold(PvKeys.sealHold, seconds: 8);

    expect(find.text('Qué sobrevive'), findsOneWidget);
    for (final c in ShareChannel.values) {
      expect(find.byKey(PvKeys.survival(c.name)), findsOneWidget);
    }
    expect(find.text('Sobrevive'), findsNWidgets(2));
    expect(find.text('La achica'), findsOneWidget);
    expect(find.text('Llega intacta'), findsOneWidget);
    expect(find.text('Donde no sobrevive, mándala como archivo.'), findsOneWidget);

    await t.tapKey(PvKeys.infoButton);
    expect(find.text('Lo medimos de verdad'), findsOneWidget);
    await t.tapKey(PvKeys.infoClose);

    await t.tapKey(PvKeys.sealedShare);
    expect(media.shared.single.$1, endsWith('.png'));
    await t.tapKey(PvKeys.sealedSave);
    expect(media.saved, hasLength(1));
    expect(find.byKey(PvKeys.sealedNotice), findsOneWidget);
    await t.tapKey(PvKeys.sealedVault);
    expect(find.byKey(PvKeys.vaultItem(0)), findsOneWidget);
    // The vault was opened with `go`: nothing is under it, so back lands on the prism.
    await t.tapKey(PvKeys.back);
    expect(find.byKey(PvKeys.home), findsOneWidget);
  });

  testWidgets('a photo that cannot be opened says so', (t) async {
    await pumpPixelVault(t, media: MemoryMediaPort(picks: [FakeEngine.photo().sublist(0, 5)]));
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.tapKey(PvKeys.hidePick);
    expect(find.text('No podemos abrir esa foto. Prueba con otra.'), findsOneWidget);
  });

  testWidgets('message over capacity blocks next', (t) async {
    await pumpPixelVault(
      t,
      engine: FakeEngine(capacity: 4),
      media: MemoryMediaPort(picks: [FakeEngine.photo()]),
    );
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'demasiado');
    expect(find.text('Te quedan -5 letras'), findsOneWidget);
    await t.tapKey(PvKeys.hideNext);
    expect(find.byKey(PvKeys.hideMessage), findsOneWidget);
  });

  testWidgets('Revelar: pick a received photo and open it', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [await sealedFile(e, 'llegó bien')]);
    await pumpPixelVault(t, engine: e, media: media);
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    expect(find.byKey(PvKeys.reveal), findsOneWidget);
    expect(find.text('Te llegó un secreto'), findsOneWidget);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('llegó bien'), findsOneWidget);
    await t.tapKey(PvKeys.back);
    await t.tapKey(PvKeys.homeVault);
    expect(find.text('Recibido'), findsOneWidget);
  });

  testWidgets('Revelar: a photo without secret, then another that has one', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [FakeEngine.photo(), await sealedFile(e, 'segunda')]);
    await pumpPixelVault(t, engine: e, media: media);
    await t.tapKey(PvKeys.homeReveal);
    expect(find.byKey(PvKeys.inboxError), findsOneWidget);
    expect(find.text('Este archivo no guarda ningún secreto.'), findsOneWidget);
    await t.tapKey(PvKeys.inboxRetry);
    await t.settle();
    expect(find.byKey(PvKeys.reveal), findsOneWidget);
  });

  testWidgets('Revelar: cancelling the picker goes back home', (t) async {
    await pumpPixelVault(t);
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    expect(find.byKey(PvKeys.home), findsOneWidget);
  });

  testWidgets('a file shared from another app opens in reveal', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort();
    await pumpPixelVault(t, engine: e, media: media);
    media.receive(await sealedFile(e, 'por WhatsApp'));
    await t.settle();
    await t.settle();
    expect(find.byKey(PvKeys.reveal), findsOneWidget);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('por WhatsApp'), findsOneWidget);
  });

  testWidgets('reveal: share again, and delete after confirming', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [await sealedFile(e, 'borrable')]);
    await pumpPixelVault(t, engine: e, media: media);
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    await t.tapKey(PvKeys.revealShare);
    expect(media.shared, hasLength(1));

    await t.tapKey(PvKeys.revealDelete);
    expect(find.text('¿Borrar este secreto?'), findsOneWidget);
    await t.tapKey(PvKeys.infoClose);
    expect(find.byKey(PvKeys.reveal), findsOneWidget);

    await t.tapKey(PvKeys.revealDelete);
    await t.tapKey(PvKeys.revealDeleteConfirm);
    await t.settle();
    expect(find.byKey(PvKeys.home), findsOneWidget);
    await t.tapKey(PvKeys.homeVault);
    expect(find.byKey(PvKeys.vaultEmpty), findsOneWidget);
  });

  testWidgets('loadApp restores the vault and settings from storage', (t) async {
    final e = FakeEngine();
    final storage = MemoryStorage();
    await storage.writeFile('v1', await sealedFile(e, 'de ayer'));
    await storage.writeIndex([VaultItem(id: 'v1', format: MediaFormat.image, lock: LockType.open, mine: false, createdAt: DateTime(2026))]);
    await storage.writeSettings(const Settings(onboardingDone: true));
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(await loadApp(engine: e, storage: storage, media: MemoryMediaPort(), keys: MemoryKeyStore()));
    await t.settle();
    expect(find.byKey(PvKeys.home), findsOneWidget);
    await t.tapKey(PvKeys.homeVault);
    await t.tapKey(PvKeys.vaultItem(0));
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('de ayer'), findsOneWidget);
  });

  testWidgets('empty vault', (t) async {
    await pumpPixelVault(t);
    await t.tapKey(PvKeys.homeVault);
    expect(find.byKey(PvKeys.vaultEmpty), findsOneWidget);
    await t.tapKey(PvKeys.back);
    expect(find.byKey(PvKeys.home), findsOneWidget);
  });
}
