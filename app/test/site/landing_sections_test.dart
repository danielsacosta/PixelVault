import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/site/landing_page.dart';
import 'package:pixelvault/site/releases.dart';
import 'package:pixelvault/site/site_app.dart';

Map<String, Object> _release(String tag, String date, {bool prerelease = false}) => {
  'tag_name': tag,
  'name': 'PixelVault ${tag.substring(1)}',
  'html_url': 'https://github.com/o/r/releases/tag/$tag',
  'published_at': '${date}T12:00:00Z',
  'target_commitish': 'main',
  'prerelease': prerelease,
  'assets': [
    {'name': 'PixelVault-$tag.apk', 'size': 86521846, 'browser_download_url': 'https://x/$tag.apk'},
  ],
};

final _releases = SiteRelease.parseAll(
  jsonEncode([
    _release('v1.1.0', '2026-12-12'),
    _release('v1.0.0', '2026-12-01'),
    {..._release('vtest', '2026-12-13'), 'tag_name': 'apk', 'prerelease': true},
  ]),
);

Future<void> _pump(WidgetTester t, {Size size = const Size(1366, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(buildSite(releases: _releases, open: (_) {}));
  await t.pump(const Duration(milliseconds: 100));
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pump();
  await t.pump(const Duration(seconds: 1));
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('numbered versions: the newest is offered, the test build is left out', (t) async {
    await _pump(t);
    expect(_releases.map((r) => r.tag), ['v1.1.0', 'v1.0.0']);
    expect(find.text('APK · 83 MB · versión 1.1.0 · 12 dic 2026'), findsOneWidget);
    expect(find.text('PixelVault 1.1.0'), findsOneWidget);
    expect(find.text('VERSIONES ANTERIORES'), findsOneWidget);
    expect(find.byKey(PvKeys.siteRelease('v1.0.0')), findsOneWidget);
    expect(find.byKey(PvKeys.siteRelease('apk')), findsNothing);
  });

  testWidgets('each question opens and closes its answer', (t) async {
    await _pump(t);
    final (question0, answer) = faqs[2];
    expect(question0, '¿Necesito internet o una cuenta?');
    expect(find.text(question0), findsOneWidget);
    expect(find.text(answer), findsNothing);
    final question = find.byKey(PvKeys.siteFaq(2));
    await _tap(t, question);
    expect(find.text(answer), findsOneWidget);
    await _tap(t, question);
    expect(find.text(answer), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the bar links go to their sections, just below the bar', (t) async {
    await _pump(t, size: const Size(1440, 900));
    for (final id in ['steps', 'carriers', 'trust', 'faq']) {
      await t.tap(find.byKey(PvKeys.siteSection('nav-$id')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
      final top = t.getTopLeft(find.byKey(PvKeys.siteSection(id))).dy;
      expect(top, inInclusiveRange(72, 140), reason: id);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('a narrow window keeps only the code link and the download button', (t) async {
    await _pump(t, size: const Size(800, 900));
    expect(find.byKey(PvKeys.siteSection('nav-steps')), findsNothing);
    expect(find.byKey(PvKeys.siteSection('nav-code')), findsOneWidget);
    expect(find.byKey(PvKeys.siteSection('nav-download')), findsOneWidget);
    // The cards scroll by one after the other.
    for (var i = 0; i < 6; i++) {
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -700));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('with reduced motion the page is all there and still', (t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1366, 900), disableAnimations: true),
        child: buildSite(releases: _releases, open: (_) {}),
      ),
    );
    await t.pump();
    await t.tap(find.byKey(PvKeys.siteSection('nav-download')));
    await t.pump();
    expect(t.getTopLeft(find.byKey(PvKeys.siteSection('downloads'))).dy, inInclusiveRange(72, 140));
    expect(t.takeException(), isNull);
  });
}
