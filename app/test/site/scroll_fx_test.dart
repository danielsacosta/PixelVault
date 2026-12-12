import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/site/releases.dart';
import 'package:pixelvault/site/scroll_fx.dart';
import 'package:pixelvault/site/site_theme.dart';

void main() {
  test('scroll progress follows the box through the window', () {
    // view: 0 peeking in at the bottom, 1 gone at the top.
    expect(scrollProgress(ScrollSpan.view, top: 800, height: 200, window: 800), 0);
    expect(scrollProgress(ScrollSpan.view, top: 300, height: 200, window: 800), 0.5);
    expect(scrollProgress(ScrollSpan.view, top: -200, height: 200, window: 800), 1);
    // exit: 0 at the top of the window, 1 once it has left.
    expect(scrollProgress(ScrollSpan.exit, top: 50, height: 400, window: 800), 0);
    expect(scrollProgress(ScrollSpan.exit, top: -100, height: 400, window: 800), 0.25);
    // focus: from start to end of the window.
    expect(scrollProgress(ScrollSpan.focus, top: 720, height: 10, window: 800, start: 0.9, end: 0.3), 0);
    expect(scrollProgress(ScrollSpan.focus, top: 480, height: 10, window: 800, start: 0.9, end: 0.3), closeTo(0.5, 1e-9));
    expect(scrollProgress(ScrollSpan.focus, top: 0, height: 10, window: 800, start: 0.9, end: 0.3), 1);
  });

  test('words light up one after another and stay faintly readable', () {
    expect(wordLight(0, 0, 10), 0.16);
    expect(wordLight(1, 9, 10), 1);
    final mid = [for (var i = 0; i < 10; i++) wordLight(0.5, i, 10)];
    expect(mid.first, 1);
    expect(mid.last, 0.16);
    for (var i = 1; i < mid.length; i++) {
      expect(mid[i], lessThanOrEqualTo(mid[i - 1]));
    }
  });

  test('stacked cards pin one under the other and dim as they are covered', () {
    StackGeometry at(double offset) => StackGeometry(count: 3, card: 500, gap: 20, pin: 90, step: 14, offset: offset);
    // Below the window: every card where it lies.
    final below = at(2000);
    expect([for (var i = 0; i < 3; i++) below.top(i)], [0, 520, 1040]);
    expect(below.height, 1540);
    expect(below.covered(0), 0);
    // Scrolled in: the first card pins at the top, the second rides over it.
    final mid = at(-300);
    expect(mid.top(0), 390);
    expect(mid.top(1), 520);
    expect(mid.covered(0), closeTo(0.74, 1e-9));
    expect(mid.covered(2), 0);
    // Past the end: they all stop at the bottom of the stack.
    final past = at(-5000);
    expect([for (var i = 0; i < 3; i++) past.top(i)], [1040, 1040, 1040]);
    expect(past.covered(0), 1);
  });

  test('sizes grow with the window within their bounds', () {
    expect(fluid(320, 44, 6.2, 88), 44);
    expect(fluid(1000, 44, 6.2, 88), 62);
    expect(fluid(3000, 44, 6.2, 88), 88);
    expect(SiteType.hero(1366).fontSize, closeTo(84.692, 1e-9));
    expect(SiteSpace.section(390), 88);
  });

  test('a pixel disc is whole pixels, symmetric, and as wide as its radius', () {
    final disc = PixelRingsPainter.disc(40, 8).getBounds();
    expect(disc, const Rect.fromLTRB(-40, -40, 40, 40));
    final recorder = ui.PictureRecorder();
    PixelRingsPainter(radii: const [20, 40], color: const Color(0xFFFFFFFF), unit: 4, t: 0.3).paint(Canvas(recorder), const Size(100, 100));
    recorder.endRecording().dispose();
    final a = PixelRingsPainter(radii: const [20], color: const Color(0xFFFFFFFF), unit: 4, t: 0.3);
    expect(a.shouldRepaint(PixelRingsPainter(radii: const [20], color: const Color(0xFFFFFFFF), unit: 4, t: 0.3)), isFalse);
    expect(a.shouldRepaint(PixelRingsPainter(radii: const [20], color: const Color(0xFFFFFFFF), unit: 4, t: 0.4)), isTrue);
  });

  test('versions read their number from the tag, or fall back to the commit', () {
    SiteRelease r(String tag, String commit) => SiteRelease(tag: tag, name: tag, published: DateTime.utc(2026), page: Uri(), commit: commit);
    expect(r('v1.2.3', '').version, '1.2.3');
    expect(r('2.0.0-beta.1', '').version, '2.0.0-beta.1');
    expect(r('apk', '744fe91605146eeaa6024724c908dd7890a8d114').version, '744fe91');
    expect(r('nightly', '').version, 'nightly');
    expect(SiteRelease.parseAll('[{"tag_name":"apk","html_url":"https://x","published_at":"2026-12-11T00:00:00Z","prerelease":true}]'), isEmpty);
  });

  testWidgets('things rise in once they come into view, and animate only on screen', (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: SiteScroll(
          controller: scroll,
          top: 0,
          child: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                const Reveal(child: Text('arriba')),
                const SizedBox(height: 3000),
                const Reveal(child: Text('abajo')),
                WhenVisible(child: Builder(builder: (c) => Text('${TickerMode.valuesOf(c).enabled}'))),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    double opacity(String text) => t.widget<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first).opacity;
    expect(opacity('arriba'), 1);
    expect(opacity('abajo'), 0);
    expect(find.text('false'), findsOneWidget);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(opacity('abajo'), 1);
    expect(find.text('true'), findsOneWidget);
  });

  testWidgets('with reduced motion everything is simply there', (t) async {
    await t.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [Reveal(child: Text('hola'))]),
        ),
      ),
    );
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('hola'), findsOneWidget);
  });
}
