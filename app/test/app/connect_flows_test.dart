import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/code_scanner.dart';
import 'package:pixelvault/data/connections_repository.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

import '../helpers/harness.dart';

Uint8List _key(int b) => Uint8List(32)..fillRange(0, 32, b);

Connection _bea(FakeEngine e) => Connection(id: 'bea', name: 'Bea', public: e.identityPublic(_key(40)), since: DateTime(2026), inPerson: true);

void main() {
  testWidgets('Conectar: your name first, then your QR; scan a friend, then remove them', (t) async {
    final e = FakeEngine();
    final scanner = MemoryCodeScanner();
    final storage = MemoryStorage();
    await pumpPixelVault(t, engine: e, scanner: scanner, storage: storage);
    await t.tapKey(PvKeys.homeConnect);
    expect(find.text('¿Cómo te llamas?'), findsOneWidget);
    expect(find.byKey(PvKeys.connectQr), findsNothing);

    await t.tapKey(PvKeys.connectNameSave);
    expect(find.text('Escribe tu nombre.'), findsOneWidget);
    await t.typeKey(PvKeys.connectName, 'Ana');
    await t.tapKey(PvKeys.connectNameSave);
    expect(find.byKey(PvKeys.connectQr), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Aún no tienes. Escanea un código o manda un secreto.'), findsOneWidget);

    // Leaving the scanner without a code changes nothing.
    await t.tapKey(PvKeys.connectScan);
    expect(find.byKey(PvKeys.scanner), findsOneWidget);
    await t.tapKey(PvKeys.back);
    expect(find.byKey(PvKeys.connectNotice), findsNothing);

    scanner.willScan('no es un código');
    await t.tapKey(PvKeys.connectScan);
    await t.tapKey(MemoryCodeScanner.tapKey);
    expect(find.text('Ese código no es de PixelVault.'), findsOneWidget);

    scanner.willScan(e.connectionCode(_key(7), 'Bea'));
    await t.tapKey(PvKeys.connectScan);
    await t.tapKey(MemoryCodeScanner.tapKey);
    expect(find.text('Listo: ya puedes mandarle secretos a Bea. Que escanee tu código también.'), findsOneWidget);
    expect(find.byKey(PvKeys.connectItem(0)), findsOneWidget);
    expect(find.textContaining('En persona · '), findsOneWidget);

    await t.tapKey(PvKeys.connectRemove(0));
    expect(find.text('¿Quitar a Bea?'), findsOneWidget);
    await t.tapKey(PvKeys.connectRemoveConfirm);
    await t.settle();
    expect(find.byKey(PvKeys.connectItem(0)), findsNothing);
    expect(await storage.readConnections(), isEmpty);
  });

  testWidgets('Conectar: send to a connection opens hide with Solo para chosen', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [FakeEngine.photo()]);
    await pumpPixelVault(t, engine: e, media: media, name: 'Ana', connections: [_bea(e)]);
    await t.tapKey(PvKeys.homeConnect);
    await t.tapKey(PvKeys.connectSend(0));
    expect(find.byKey(PvKeys.hide), findsOneWidget);
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'solo tú');
    expect(find.text('Va firmado como Ana.'), findsOneWidget);
    await t.tapKey(PvKeys.hideNext);
    expect(find.text('Solo para'), findsOneWidget);
    await t.tapKey(PvKeys.hideNext);
    await t.hold(PvKeys.sealHold, seconds: 8);
    expect(find.text('Solo el celular de Bea puede abrirlo. Ya está en tu bóveda.'), findsOneWidget);
    expect(e.lastSender!.name, 'Ana');

    // Your own copy is for Bea: your phone cannot open it, and says so.
    await t.tapKey(PvKeys.sealedVault);
    expect(find.text('Para Bea'), findsOneWidget);
    await t.tapKey(PvKeys.vaultItem(0));
    expect(find.text('Lo sellaste para Bea. Solo su celular puede abrirlo.'), findsOneWidget);
  });

  testWidgets('hide: Solo para without connections points to Conectar; picking one enables next', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [FakeEngine.photo()]);
    await pumpPixelVault(t, engine: e, media: media);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'hola');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.lockNext);
    await t.tapKey(PvKeys.lockNext);
    expect(find.text('Primero conéctate con alguien: escanea su código.'), findsOneWidget);
    await t.tapKey(PvKeys.lockConnect);
    expect(find.byKey(PvKeys.connect), findsOneWidget);
    await t.tapKey(PvKeys.back);
    expect(find.byKey(PvKeys.hide), findsOneWidget);
  });

  testWidgets('hide: choose the recipient from the chips', (t) async {
    final e = FakeEngine();
    final media = MemoryMediaPort(picks: [FakeEngine.photo()]);
    await pumpPixelVault(t, engine: e, media: media, connections: [_bea(e)]);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('image'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'hola');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.lockPrev);
    await t.tapKey(PvKeys.lockPrev);
    await t.tapKey(PvKeys.lockPrev); // wraps around to Solo para
    await t.tapKey(PvKeys.hideNext);
    expect(find.byKey(PvKeys.sealHold), findsNothing, reason: 'nobody chosen yet');
    await t.tapKey(PvKeys.lockTo(0));
    await t.tapKey(PvKeys.hideNext);
    expect(find.byKey(PvKeys.sealHold), findsOneWidget);
  });

  testWidgets('a secret from someone new: verified origin, badge, request, accept', (t) async {
    final e = FakeEngine();
    final me = identityOf(e);
    final dani = e.identityNew();
    final file = await sealedFile(
      e,
      'hola Ana',
      lock: RecipientLock(public: me.public),
      sender: SealSender(secret: dani, name: 'Dani'),
    );
    final media = MemoryMediaPort(picks: [file]);
    await pumpPixelVault(t, engine: e, media: media, identity: me);
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    expect(find.text('De Dani'), findsOneWidget);
    expect(find.text('Verificado'), findsOneWidget);
    expect(find.byKey(PvKeys.revealRequest), findsNothing, reason: 'shown once revealed');
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('hola Ana'), findsOneWidget);
    expect(find.text('Dani quiere conectar contigo'), findsOneWidget);

    await t.tapKey(PvKeys.back);
    expect(find.byKey(PvKeys.homeConnectBadge), findsOneWidget);
    await t.tapKey(PvKeys.homeConnect);
    expect(find.text('¿Cómo te llamas?'), findsOneWidget, reason: 'requests wait until you have a name');
    await t.typeKey(PvKeys.connectName, 'Ana');
    await t.tapKey(PvKeys.connectNameSave);
    await t.tapKey(PvKeys.connectRequest(0));
    expect(find.byKey(PvKeys.request), findsOneWidget);
    expect(find.byKey(PvKeys.requestSafety), findsOneWidget);
    await t.tapKey(PvKeys.requestAccept);
    await t.settle();
    expect(find.byKey(PvKeys.connect), findsOneWidget);
    expect(find.byKey(PvKeys.connectRequest(0)), findsNothing);
    expect(find.byKey(PvKeys.connectItem(0)), findsOneWidget);
    expect(find.textContaining('A distancia · '), findsOneWidget);
  });

  testWidgets('request from the reveal banner: asks your name, or decline', (t) async {
    final e = FakeEngine();
    final dani = e.identityNew();
    final file = await sealedFile(
      e,
      'abierto',
      sender: SealSender(secret: dani, name: 'Dani'),
    );
    final media = MemoryMediaPort(picks: [file]);
    await pumpPixelVault(t, engine: e, media: media);
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    expect(find.text('Firmado como Dani'), findsOneWidget, reason: 'an open lock cannot prove who sent it');
    await t.hold(PvKeys.revealHold, seconds: 20);
    await t.tapKey(PvKeys.revealRequest);
    expect(find.text('Tu nombre, para que sepa que eres tú:'), findsOneWidget);
    await t.tapKey(PvKeys.requestAccept);
    expect(find.text('Escribe tu nombre.'), findsOneWidget);
    await t.tapKey(PvKeys.requestDecline);
    await t.settle();
    expect(find.byKey(PvKeys.reveal), findsOneWidget);
    expect(find.byKey(PvKeys.revealRequest), findsNothing);
  });

  testWidgets('a request that no longer exists says so', (t) async {
    await pumpPixelVault(t);
    final ctx = t.element(find.byKey(PvKeys.home));
    unawaited(GoRouter.of(ctx).push('/request/nada'));
    await t.settle();
    expect(find.text('Esta solicitud ya no existe.'), findsOneWidget);
    expect(find.byKey(PvKeys.requestAccept), findsNothing);
  });

  testWidgets('a Solo para secret for someone else is turned away', (t) async {
    final e = FakeEngine();
    final file = await sealedFile(
      e,
      'no es tuyo',
      lock: RecipientLock(public: e.identityPublic(_key(99))),
      sender: SealSender(secret: _key(98), name: 'Dani'),
    );
    await pumpPixelVault(
      t,
      engine: e,
      media: MemoryMediaPort(picks: [file]),
    );
    await t.tapKey(PvKeys.homeReveal);
    await t.settle();
    expect(find.text('Este secreto es para otra persona.'), findsOneWidget);
  });
}
