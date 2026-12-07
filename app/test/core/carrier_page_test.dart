import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/design/widgets/pixel_qr.dart';
import 'package:pixelvault/core/design/widgets/pv_field.dart';
import 'package:pixelvault/core/design/widgets/pv_page.dart';
import 'package:pixelvault/core/motion/carrier_view.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  test('carrier painter draws every phase of both modes without throwing', () {
    for (final mode in CarrierMode.values) {
      for (var i = 0; i <= 40; i++) {
        final p = i / 40;
        for (final (working, finish) in [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5), (0.0, 1.0)]) {
          final recorder = ui.PictureRecorder();
          CarrierPainter(mode: mode, p: p, t: p * 3, working: working, finish: finish).paint(Canvas(recorder), const Size(320, 196));
          recorder.endRecording().dispose();
        }
      }
    }
  });

  test('carrier painter repaints only when something moved', () {
    final a = CarrierPainter(mode: CarrierMode.seal, p: 0.5, t: 1);
    expect(a.shouldRepaint(CarrierPainter(mode: CarrierMode.seal, p: 0.5, t: 1)), isFalse);
    expect(a.shouldRepaint(CarrierPainter(mode: CarrierMode.seal, p: 0.6, t: 1)), isTrue);
    expect(a.shouldRepaint(CarrierPainter(mode: CarrierMode.reveal, p: 0.5, t: 1)), isTrue);
  });

  testWidgets('carrier view: holding, waiting on the engine, then the closing pulse', (t) async {
    Future<void> show(double p, {bool working = false, bool done = false}) async {
      await t.pumpWidget(
        _wrap(
          SizedBox(
            width: 320,
            height: 196,
            child: CarrierView(photo: null, mode: CarrierMode.reveal, progress: p, working: working, done: done),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
    }

    await show(0);
    await show(0.5);
    await show(0.9, working: true);
    await show(1, done: true);
    await t.pump(const Duration(seconds: 2));
    expect(find.byType(CarrierView), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('page: header, body and actions scroll together; nothing is pinned', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const bodyKey = Key('body');
    await t.pumpWidget(
      _wrap(
        PvPage(
          bodyKey: bodyKey,
          header: const PvHeader(title: 'Título'),
          body: Column(children: [for (var i = 0; i < 30; i++) SizedBox(height: 40, child: Text('fila $i'))]),
          footer: const SizedBox(height: 56, child: Text('pie')),
        ),
      ),
    );
    await t.pump();
    expect(find.text('pie').hitTestable(), findsNothing, reason: 'the actions come after the content, not on top of it');
    final titleY = t.getTopLeft(find.text('Título')).dy;

    await t.drag(find.byKey(bodyKey), const Offset(0, -4000));
    await t.pump();
    expect(find.text('Título').hitTestable(), findsNothing, reason: 'the header scrolls away with the page');
    expect(find.text('pie').hitTestable(), findsOneWidget);
    expect(find.text('fila 29'), findsOneWidget);
    expect(find.byType(Scrollable), findsOneWidget, reason: 'one scroll for the whole screen');

    await t.drag(find.byKey(bodyKey), const Offset(0, 4000));
    await t.pump();
    expect(t.getTopLeft(find.text('Título')).dy, titleY);
  });

  testWidgets('a page that fits does not scroll at all and keeps its actions at the bottom', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      _wrap(
        const PvPage(
          body: Text('corto'),
          footer: SizedBox(height: 56, child: Text('pie')),
        ),
      ),
    );
    await t.pump();
    final position = t.state<ScrollableState>(find.byType(Scrollable)).position;
    expect(position.maxScrollExtent, 0);
    expect(t.getBottomLeft(find.text('pie')).dy, greaterThan(600));
  });

  testWidgets('the keyboard pushes the whole page up: the field and its button stay visible', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      _wrap(
        const PvPage(
          header: PvHeader(title: 'Título'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 320),
              PvField(key: Key('campo'), hint: 'Tu nombre'),
              Spacer(),
            ],
          ),
          footer: SizedBox(height: 56, child: Text('pie')),
        ),
      ),
    );
    await t.tap(find.byType(EditableText));
    await t.pump();
    // The keyboard takes the lower 300 px.
    t.view.viewInsets = FakeViewPadding(bottom: 300 * t.view.devicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    await t.pump();
    await t.pump();
    final visibleBottom = 700 - 300;
    expect(t.getBottomLeft(find.text('pie')).dy, lessThanOrEqualTo(visibleBottom + 0.5), reason: 'the button shows above the keyboard');
    expect(t.getTopLeft(find.byType(EditableText)).dy, greaterThanOrEqualTo(0), reason: 'and the field too');
  });

  testWidgets('pixel QR and field render', (t) async {
    final changes = <String>[];
    await t.pumpWidget(
      _wrap(
        Material(
          child: Column(
            children: [
              SizedBox(width: 100, height: 100, child: PixelQr(size: 21, dark: (x, y) => (x + y).isEven)),
              PvField(hint: 'Tu nombre', onChanged: changes.add, multiline: true),
            ],
          ),
        ),
      ),
    );
    await t.enterText(find.byType(EditableText), 'Ana');
    expect(changes, ['Ana']);
    expect(find.byType(PixelQr), findsOneWidget);
  });
}
