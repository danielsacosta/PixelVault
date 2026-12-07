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

  testWidgets('page: the body scrolls as one, footer stays put, fades only where content hides', (t) async {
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
    await t.pump(const Duration(milliseconds: 300));
    final footerY = t.getTopLeft(find.text('pie')).dy;
    double opacity(int i) => t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).at(i)).opacity;
    expect(opacity(0), 0, reason: 'nothing above yet');
    expect(opacity(1), 1, reason: 'more below');

    await t.drag(find.byKey(bodyKey), const Offset(0, -4000));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(opacity(0), 1);
    expect(opacity(1), 0);
    expect(t.getTopLeft(find.text('pie')).dy, footerY, reason: 'the footer is sticky');
    expect(find.text('fila 29'), findsOneWidget);
  });

  testWidgets('a short page does not scroll and shows no fades', (t) async {
    await t.pumpWidget(_wrap(const PvPage(body: Text('corto'))));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    for (final o in t.widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))) {
      expect(o.opacity, 0);
    }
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
