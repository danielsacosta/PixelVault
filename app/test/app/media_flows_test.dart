import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/design/widgets/spectrogram.dart';
import 'package:pixelvault/core/motion/film_painter.dart';
import 'package:pixelvault/core/motion/sound_painter.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/media_port.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

import '../helpers/harness.dart';

void main() {
  testWidgets('hide in an audio: its spectrogram, what survives, then reveal it', (t) async {
    final media = MemoryMediaPort(picks: [FakeEngine.audio(seconds: 60)]);
    await pumpPixelVault(t, media: media);
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('audio'));
    expect(find.text('Toca el recuadro para elegir el audio.'), findsOneWidget);
    await t.tapKey(PvKeys.hidePick);
    expect(media.asked, [MediaFormat.audio]);
    expect(find.byType(Spectrogram), findsOneWidget);
    expect(find.text('Cambiar audio'), findsOneWidget);
    await t.typeKey(PvKeys.hideMessage, 'escúchalo');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.hideNext);
    await t.hold(PvKeys.sealHold, seconds: 8);

    expect(find.textContaining('Suena igual que antes'), findsOneWidget);
    expect(find.text('Lo comprime'), findsOneWidget);
    expect(find.text('Llega intacto'), findsOneWidget);
    expect(find.text('Donde no sobrevive, mándalo como archivo.'), findsOneWidget);
    await t.tapKey(PvKeys.sealedShare);
    expect(media.shared.single.$1, endsWith('.wav'));

    await t.tapKey(PvKeys.sealedVault);
    await t.tapKey(PvKeys.vaultItem(0));
    expect(find.byType(Spectrogram), findsOneWidget);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('escúchalo'), findsOneWidget);
  });

  testWidgets('a loader plays while the file opens; each format seals with its own animation', (t) async {
    Iterable<CustomPainter> painters() => t.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<CustomPainter>();
    final engine = FakeEngine(delay: const Duration(milliseconds: 400));
    await pumpPixelVault(
      t,
      engine: engine,
      media: MemoryMediaPort(picks: [FakeEngine.video()]),
    );
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('video'));
    await t.tap(find.byKey(PvKeys.hidePick));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(PvKeys.hideLoading), findsOneWidget);
    expect(find.text('Leyendo el video'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.byKey(PvKeys.hideLoading), findsNothing);
    expect(find.text('Cambiar video'), findsOneWidget);
    await t.typeKey(PvKeys.hideMessage, 'rueda');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.hideNext);
    expect(painters().whereType<FilmPainter>(), isNotEmpty);
    expect(painters().whereType<SoundPainter>(), isEmpty);
  });

  testWidgets('audio seals over its bands', (t) async {
    await pumpPixelVault(t, media: MemoryMediaPort(picks: [FakeEngine.audio(seconds: 60)]));
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('audio'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'suena');
    await t.tapKey(PvKeys.hideNext);
    await t.tapKey(PvKeys.hideNext);
    final painters = t.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<SoundPainter>();
    expect(painters.single.rows, greaterThan(0), reason: 'aligned with the clip\'s spectrogram');
  });

  testWidgets('a clip too long says so', (t) async {
    await pumpPixelVault(
      t,
      media: MemoryMediaPort(picks: [FakeEngine.video(frames: 30 * 601)]),
    );
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('video'));
    await t.tapKey(PvKeys.hidePick);
    expect(find.text('Ese video dura más de 10 minutos. Recórtalo y vuelve a intentar.'), findsOneWidget);
  });

  testWidgets('Tiempo in a video: choose how long, then wait for it to open', (t) async {
    final engine = FakeEngine(squaringsPerSecond: 8, delay: const Duration(milliseconds: 10));
    await pumpPixelVault(
      t,
      engine: engine,
      media: MemoryMediaPort(picks: [FakeEngine.video()]),
    );
    await t.tapKey(PvKeys.prism);
    await t.tapKey(PvKeys.petal('video'));
    await t.tapKey(PvKeys.hidePick);
    await t.typeKey(PvKeys.hideMessage, 'paciencia');
    await t.tapKey(PvKeys.hideNext);
    for (var i = 0; i < 3; i++) {
      await t.tapKey(PvKeys.lockNext);
    }
    expect(find.text('Tiempo'), findsOneWidget);
    await t.tapKey(PvKeys.lockTime(0));
    expect(find.textContaining('Quien lo abra espera 1 minuto'), findsOneWidget);
    await t.tapKey(PvKeys.hideNext);
    await t.hold(PvKeys.sealHold, seconds: 8);
    expect(find.textContaining('Se ve igual que antes'), findsOneWidget);

    await t.tapKey(PvKeys.sealedVault);
    await t.tapKey(PvKeys.vaultItem(0));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.byKey(PvKeys.revealTime), findsOneWidget);
    expect(find.textContaining('Si sales, sigue donde quedó.'), findsOneWidget);
    for (var i = 0; i < 40 && find.byKey(PvKeys.revealTime).evaluate().isNotEmpty; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byKey(PvKeys.revealTime), findsNothing);
    await t.hold(PvKeys.revealHold, seconds: 20);
    expect(find.text('paciencia'), findsOneWidget);
  });
}
