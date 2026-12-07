import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/design/theme.dart';
import 'package:pixelvault/core/design/widgets/info_sheet.dart';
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

  testWidgets('sheets use the app text style: no yellow debug underline, regular weight', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildPvTheme(),
        // No Scaffold: a dialog route has no Material above it, like in the app.
        home: Builder(
          builder: (context) => GestureDetector(
            key: const Key('abrir'),
            behavior: HitTestBehavior.opaque,
            onTap: () => showConfirmSheet(context, title: '¿Borrar?', body: 'Se borra.', confirm: 'Borrar', confirmKey: const Key('ok')),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('abrir')));
    await t.pumpAndSettle();
    for (final text in ['¿Borrar?', 'Se borra.', 'Borrar']) {
      final style = t.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText))).text.style!;
      expect(style.decoration ?? TextDecoration.none, TextDecoration.none, reason: text);
      expect(style.fontWeight ?? FontWeight.w400, FontWeight.w400, reason: text);
    }
  });
}
