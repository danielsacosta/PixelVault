import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/design/tokens.dart';
import 'package:pixelvault/core/design/widgets/spectrogram.dart';

void main() {
  test('quiet is the background, loud is the light accent', () {
    expect(SpectrogramPainter.shade(0), PvColors.surface1);
    expect(SpectrogramPainter.shade(153), PvColors.accent);
    expect(SpectrogramPainter.shade(255), PvColors.accentLight);
  });

  test('repaints only when the clip changes', () {
    final a = Uint8List(4);
    final p = SpectrogramPainter(levels: a, columns: 2, rows: 2);
    expect(p.shouldRepaint(SpectrogramPainter(levels: a, columns: 2, rows: 2)), isFalse);
    expect(p.shouldRepaint(SpectrogramPainter(levels: Uint8List(4), columns: 2, rows: 2)), isTrue);
    expect(p.shouldRepaint(SpectrogramPainter(levels: a, columns: 4, rows: 1)), isTrue);
  });

  testWidgets('draws a full clip and survives an empty one', (t) async {
    for (final (levels, columns, rows) in [(Uint8List.fromList(List.generate(12, (i) => i * 20)), 4, 3), (Uint8List(0), 0, 0), (Uint8List(2), 4, 3)]) {
      await t.pumpWidget(
        Center(
          child: SizedBox(
            width: 80,
            height: 40,
            child: Spectrogram(levels: levels, columns: columns, rows: rows),
          ),
        ),
      );
      expect(find.byType(Spectrogram), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });
}
