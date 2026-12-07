import 'package:material_ui/material_ui.dart';

import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';
import 'pixel_icon.dart';
import 'pv_button.dart';

/// One line of an info sheet.
class InfoItem {
  const InfoItem(this.title, this.body, {this.active = false});

  final String title;
  final String body;
  final bool active;
}

/// The "!" detail button: explanations live behind it, never as small text.
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.title, required this.items});

  final String title;
  final List<InfoItem> items;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Más detalles',
      child: GestureDetector(
        key: PvKeys.infoButton,
        behavior: HitTestBehavior.opaque,
        onTap: () => showInfoSheet(context, title: title, items: items),
        child: const SizedBox(
          width: PvSpace.touch,
          height: PvSpace.touch,
          child: Align(
            alignment: Alignment.centerRight,
            child: PixelBox(
              color: PvColors.surface3,
              step: 2,
              width: 28,
              height: 28,
              child: Center(child: PixelIcon(PixelIcons.info, size: 14, color: PvColors.accent)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with a title, a list of items and a close button.
Future<void> showInfoSheet(BuildContext context, {required String title, required List<InfoItem> items}) {
  return _showSheet<void>(
    context,
    builder: (context) => [
      Text(title, style: PvType.heading),
      const SizedBox(height: PvSpace.l),
      for (final it in items) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(width: 10, height: 10, color: it.active ? PvColors.accent : PvColors.surface3),
            ),
            const SizedBox(width: PvSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(it.title, style: PvType.body),
                  Text(it.body, style: PvType.label.copyWith(color: PvColors.inkMuted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: PvSpace.m),
      ],
      PvButton(key: PvKeys.infoClose, label: 'Entendido', onPressed: () => Navigator.of(context).pop()),
    ],
  );
}

/// Asks before something that cannot be undone. True only if confirmed.
Future<bool> showConfirmSheet(BuildContext context, {required String title, required String body, required String confirm, required Key confirmKey}) async {
  final ok = await _showSheet<bool>(
    context,
    builder: (context) => [
      Text(title, style: PvType.heading),
      const SizedBox(height: PvSpace.s),
      Text(body, style: PvType.body.copyWith(color: PvColors.inkMuted)),
      const SizedBox(height: PvSpace.l),
      PvButton(key: confirmKey, label: confirm, onPressed: () => Navigator.of(context).pop(true)),
      const SizedBox(height: PvSpace.s),
      PvButton(key: PvKeys.infoClose, label: 'Cancelar', tone: PvButtonTone.secondary, onPressed: () => Navigator.of(context).pop(false)),
    ],
  );
  return ok ?? false;
}

Future<T?> _showSheet<T>(BuildContext context, {required List<Widget> Function(BuildContext) builder}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: PvColors.scrim,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(PvSpace.m),
        child: Material(
          type: MaterialType.transparency,
          child: DefaultTextStyle(
            style: PvType.body,
            child: PixelBox(
              key: PvKeys.infoSheet,
              color: PvColors.surface2,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: builder(context)),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, anim, _, child) {
      final t = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return SlideTransition(
        position: Tween(begin: const Offset(0, 0.2), end: Offset.zero).animate(t),
        child: FadeTransition(opacity: t, child: child),
      );
    },
  );
}
