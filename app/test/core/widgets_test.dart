import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/design/theme.dart';
import 'package:pixelvault/core/design/widgets/info_sheet.dart';
import 'package:pixelvault/core/mascot/vix_sprite.dart';
import 'package:pixelvault/core/testing/keys.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: buildPvTheme(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('info sheet opens and closes', (t) async {
    await t.pumpWidget(_wrap(const InfoButton(title: 'Cómo funciona', items: [InfoItem('Paso', 'Detalle', active: true), InfoItem('Otro', 'Más')])));
    await t.tap(find.byKey(PvKeys.infoButton));
    await t.pumpAndSettle();
    expect(find.byKey(PvKeys.infoSheet), findsOneWidget);
    expect(find.text('Detalle'), findsOneWidget);
    await t.tap(find.byKey(PvKeys.infoClose));
    await t.pumpAndSettle();
    expect(find.byKey(PvKeys.infoSheet), findsNothing);
  });

  testWidgets('every mascot mood paints', (t) async {
    for (final m in VixMood.values) {
      await t.pumpWidget(_wrap(VixSprite(mood: m, size: 80, frameB: m.index.isOdd)));
      expect(find.byType(VixSprite), findsOneWidget);
    }
  });
}
