import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/vault_repository.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/features/home/presentation/home_screen.dart' show petalAt, petalPath;
import 'package:pixelvault/features/home/presentation/prism.dart';

import '../helpers/harness.dart';

VaultItem _item(String id) =>
    VaultItem(id: id, format: MediaFormat.image, lock: LockType.open, mine: false, createdAt: DateTime(2026), fingerprint: id.hashCode);

void main() {
  group('petal path', () {
    test('starts in the prism, ends in place, one option after another', () {
      for (var i = 0; i < 3; i++) {
        expect(petalPath(0, i), 0);
        expect(petalPath(1, i), closeTo(1, 1e-9));
      }
      expect(petalPath(0.4, 0), greaterThan(petalPath(0.4, 1)));
      expect(petalPath(0.4, 1), greaterThan(petalPath(0.4, 2)));
    });

    test('moves without jumps and overshoots a little before settling', () {
      var prev = petalPath(0, 0), peak = 0.0;
      for (var k = 1; k <= 1000; k++) {
        final e = petalPath(k / 1000, 0);
        expect((e - prev).abs(), lessThan(0.02), reason: 'no jump at v=${k / 1000}');
        peak = e > peak ? e : peak;
        prev = e;
      }
      expect(peak, inInclusiveRange(1.02, 1.15));
    });

    test('leaves from the centre and lands on its angle', () {
      const c = Offset(100, 100);
      expect(petalAt(c, -90, 80, 0), c);
      final end = petalAt(c, -90, 80, 1);
      expect(end.dx, closeTo(100, 1e-9));
      expect(end.dy, closeTo(20, 1e-9));
    });
  });

  test('prism and halo paint every moment of the transition', () {
    for (var k = 0; k <= 20; k++) {
      final r = ui.PictureRecorder();
      PrismPainter(k / 20).paint(Canvas(r), const Size(120, 120));
      r.endRecording().dispose();
    }
    expect(PrismPainter(0.2).shouldRepaint(PrismPainter(0.3)), isTrue);
    expect(PrismPainter(0.2).shouldRepaint(PrismPainter(0.2)), isFalse);
  });

  testWidgets('opening: the options come out gradually, then can be tapped', (t) async {
    await pumpPixelVault(t, vault: [_item('a'), _item('b')]);
    expect(find.byKey(PvKeys.petal('image')), findsNothing);
    expect(find.text('Nuevo'), findsNWidgets(2));

    await t.tap(find.byKey(PvKeys.prism));
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    // Mid-way: the photo option is on its way, both captions are crossfading.
    expect(find.byKey(PvKeys.petal('image')), findsOneWidget);
    final mid = t.getCenter(find.byKey(PvKeys.petal('image')));

    await t.pump(const Duration(milliseconds: 700));
    final end = t.getCenter(find.byKey(PvKeys.petal('image')));
    expect(end.dy, lessThan(mid.dy), reason: 'it kept travelling up to its place');
    expect(find.text('Nuevo'), findsNothing, reason: 'received items went into the prism');
    expect(find.text('¿Dónde lo escondes?'), findsOneWidget);

    await t.tapKey(PvKeys.petal('image'));
    expect(find.byKey(PvKeys.hide), findsOneWidget);
  });

  testWidgets('tapping again mid-way turns back smoothly and closes', (t) async {
    await pumpPixelVault(t, vault: [_item('a')]);
    await t.tap(find.byKey(PvKeys.prism));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    final going = t.getCenter(find.byKey(PvKeys.petal('image')));

    await t.tap(find.byKey(PvKeys.prism));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final back = t.getCenter(find.byKey(PvKeys.petal('image')));
    expect((back - going).distance, lessThan(40), reason: 'it turns around from where it was, no jump');

    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(PvKeys.petal('image')), findsNothing);
    expect(find.text('Nuevo'), findsOneWidget);
    expect(find.text('Toca el prisma para esconder'), findsOneWidget);
  });
}
