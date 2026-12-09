import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/core/design/widgets/spectrogram.dart';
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
