import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/data/code_scanner.dart';
import 'package:pixelvault/data/connections_repository.dart';
import 'package:pixelvault/data/identity.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/data/settings_repository.dart';
import 'package:pixelvault/data/storage.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

/// Pumps the whole app with a [FakeEngine], in-memory storage and a scripted
/// [MemoryMediaPort]. Never uses `pumpAndSettle`: ambient loops keep
/// animating, so we advance time explicitly.
Future<FakeEngine> pumpPixelVault(
  WidgetTester tester, {
  bool onboardingDone = true,
  FakeEngine? engine,
  MemoryMediaPort? media,
  VaultStorage? storage,
  List<VaultItem> vault = const [],
  List<Connection> connections = const [],
  String name = '',
  Identity? identity,
  MemoryCodeScanner? scanner,
  Size size = const Size(390, 844),
}) async {
  final e = engine ?? FakeEngine();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    buildApp(
      engine: e,
      media: media,
      storage: storage,
      vault: vault,
      connections: connections,
      identity: identity ?? identityOf(e),
      scanner: scanner,
      settings: Settings(onboardingDone: onboardingDone, name: name),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return e;
}

extension Steps on WidgetTester {
  /// Advances one route transition. Each `pump` renders a single frame, and
  /// go_router applies a push one frame later, so we pump a few short frames.
  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> tapKey(Key key) async {
    await ensureVisible(find.byKey(key));
    await pump(); // lay out at the new scroll offset before tapping
    await tap(find.byKey(key));
    await settle();
  }

  Future<void> typeKey(Key key, String text) async {
    await enterText(find.byKey(key), text);
    await pump();
  }

  /// Presses and holds [key] for [seconds] of simulated time, in 50 ms frames.
  Future<void> hold(Key key, {double seconds = 12}) async {
    final g = await startGesture(getCenter(find.byKey(key)));
    for (var t = 0.0; t < seconds; t += 0.05) {
      await pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle();
  }
}

PvImage tinyImage([int w = 16, int h = 16]) => PvImage(width: w, height: h, rgba: Uint8List(w * h * 4));

/// A fresh identity from [e], like the one a phone makes on first launch.
Identity identityOf(EngineGateway e) {
  final secret = e.identityNew();
  return Identity(secret: secret, public: e.identityPublic(secret));
}

/// A fake file that already carries [message], as someone would send it.
Future<Uint8List> sealedFile(FakeEngine e, String message, {LockChoice lock = const OpenLock(), SealSender? sender}) async =>
    e.encodePng(await e.sealImage(tinyImage(32, 32), message, lock, sender: sender));
