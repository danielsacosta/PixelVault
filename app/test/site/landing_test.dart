import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/motion/carrier_view.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/site/demo_stage.dart';
import 'package:pixelvault/site/landing_page.dart';
import 'package:pixelvault/site/releases.dart';
import 'package:pixelvault/site/site_app.dart';

final _releases = SiteRelease.parseAll(
  jsonEncode([
    {
      'tag_name': 'apk',
      'name': 'PixelVault 744fe91',
      'html_url': 'https://github.com/o/r/releases/tag/apk',
      'published_at': '2026-12-11T17:33:10Z',
      'target_commitish': '744fe91605146eeaa6024724c908dd7890a8d114',
      'assets': [
        {'name': 'PixelVault-744fe91.apk', 'size': 86521846, 'browser_download_url': 'https://x/PixelVault-744fe91.apk'},
      ],
    },
    {'tag_name': 'v0', 'name': 'Primera', 'html_url': 'https://github.com/o/r/releases/tag/v0', 'published_at': '2026-11-01T00:00:00Z', 'assets': <Object>[]},
  ]),
);

Future<List<Uri>> _pump(WidgetTester t, {Size size = const Size(1366, 900), List<SiteRelease>? releases}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final opened = <Uri>[];
  await t.pumpWidget(buildSite(releases: releases ?? _releases, open: opened.add));
  await t.pump(const Duration(milliseconds: 100));
  return opened;
}

Future<void> _tap(WidgetTester t, Key key) async {
  // To the middle of the window: the bar floats over the top of the page.
  await Scrollable.ensureVisible(t.element(find.byKey(key)), alignment: 0.5);
  // Long enough for what rises into view to settle where it is tapped.
  await t.pump();
  await t.pump(const Duration(seconds: 1));
  await t.tap(find.byKey(key));
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('the landing tells what PixelVault is and offers the latest APK', (t) async {
    final opened = await _pump(t);
    expect(find.text('Tu secreto viaja dentro de una foto.'), findsOneWidget);
    expect(find.text('APK · 83 MB · versión 744fe91 · 11 dic 2026'), findsOneWidget);
    for (final id in ['steps', 'trust', 'downloads', 'footer']) {
      expect(find.byKey(PvKeys.siteSection(id)), findsOneWidget, reason: id);
    }
    await _tap(t, PvKeys.siteDownload);
    await _tap(t, PvKeys.siteSource);
    expect(opened, [Uri.parse('https://x/PixelVault-744fe91.apk'), SiteLinks.repo]);
    expect(t.takeException(), isNull);
  });

  testWidgets('every release has its card, and the links go where they say', (t) async {
    final opened = await _pump(t);
    expect(find.text('PixelVault 744fe91'), findsOneWidget);
    expect(find.text('ÚLTIMA'), findsOneWidget);
    expect(find.text('11 dic 2026 · commit 744fe91 · 83 MB'), findsOneWidget);
    expect(find.text('1 nov 2026'), findsOneWidget);
    await _tap(t, PvKeys.siteRelease('apk'));
    await _tap(t, PvKeys.siteRelease('v0'));
    await _tap(t, PvKeys.siteReleases);
    await _tap(t, PvKeys.siteSection('footer-license'));
    await _tap(t, PvKeys.siteSection('footer-code'));
    await _tap(t, PvKeys.siteSection('nav-code'));
    expect(opened, [
      Uri.parse('https://x/PixelVault-744fe91.apk'),
      Uri.parse('https://github.com/o/r/releases/tag/v0'),
      SiteLinks.releases,
      SiteLinks.license,
      SiteLinks.repo,
      SiteLinks.repo,
    ]);
  });

  testWidgets('"Descargar" in the bar scrolls down to the releases', (t) async {
    await _pump(t);
    final before = t.getTopLeft(find.byKey(PvKeys.siteSection('downloads'))).dy;
    await t.tap(find.byKey(PvKeys.siteSection('nav-download')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(t.getTopLeft(find.byKey(PvKeys.siteSection('downloads'))).dy, lessThan(before - 1000));
  });

  testWidgets('the carrier chips take you to the photo, audio and video demos', (t) async {
    await _pump(t);
    final stages = find.byType(DemoStage);
    // The hero shows the photo; then one card per carrier.
    expect([for (final s in t.widgetList<DemoStage>(stages)) s.kind], [CarrierKind.photo, ...CarrierKind.values]);
    for (final kind in [CarrierKind.audio, CarrierKind.video, CarrierKind.photo]) {
      await _tap(t, PvKeys.siteCarrier(kind.name));
      await t.pump(const Duration(milliseconds: 700));
      final top = t.getTopLeft(find.byWidgetPredicate((w) => w is DemoStage && w.kind == kind).last).dy;
      expect(top, inInclusiveRange(0, 900), reason: kind.name);
    }
    expect(find.textContaining('tres bandas de la voz'), findsOneWidget);
    expect(t.takeException(), isNull);
    // The demos keep playing: later frames say how far they got.
    await t.pump(const Duration(seconds: 3));
    expect(find.textContaining(RegExp(r'^(Escribiendo|Leyendo) el bit \d+ de 240\.$|^Los 240 bits')), findsWidgets);
  });

  testWidgets('on a phone it is one column, with nothing cut off', (t) async {
    await _pump(t, size: const Size(390, 844));
    expect(find.byKey(PvKeys.siteSection('nav-download')), findsNothing);
    expect(t.getSize(find.byKey(PvKeys.siteDownload)).width, 350);
    final steps = find.byKey(PvKeys.siteSection('steps'));
    await t.ensureVisible(steps);
    await t.pump(const Duration(milliseconds: 50));
    expect(t.takeException(), isNull);
  });

  testWidgets('without releases it still sends you to them', (t) async {
    final opened = await _pump(t, releases: const []);
    expect(find.text('Ver versiones'), findsOneWidget);
    expect(find.text('Las versiones se publican en GitHub.'), findsOneWidget);
    expect(find.text('Android · código abierto (GPL 3.0)'), findsOneWidget);
    await _tap(t, PvKeys.siteDownload);
    expect(opened, [SiteLinks.releases]);
    expect(releasesJson, isEmpty, reason: 'tests are built without PV_RELEASES');
  });
}
