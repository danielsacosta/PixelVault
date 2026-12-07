import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/app/bootstrap.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

/// Pumps the whole app with a [FakeEngine]. Never uses `pumpAndSettle`:
/// ambient loops keep animating, so we advance time explicitly.
Future<FakeEngine> pumpPixelVault(WidgetTester tester, {bool onboardingDone = true, FakeEngine? engine}) async {
  final e = engine ?? FakeEngine();
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(buildApp(engine: e, onboardingDone: onboardingDone));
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

PvImage tinyImage([int w = 16, int h = 16]) => PvImage(width: w, height: h, rgba: Uint8ListX.filled(w * h * 4));

abstract final class Uint8ListX {
  static Uint8List filled(int n) => Uint8List(n);
}
