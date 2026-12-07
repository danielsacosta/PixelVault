import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/status_mark.dart';
import '../../../core/testing/keys.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';

const _formatIcons = {MediaFormat.image: PixelIcons.image, MediaFormat.audio: PixelIcons.audio, MediaFormat.video: PixelIcons.video};

/// Who a vault item is from or for, in one short line.
String vaultLabel(VaultItem i) {
  if (i.mine) return i.toName == null ? 'Tuyo' : 'Para ${i.toName}';
  return i.senderName == null ? 'Recibido' : 'De ${i.senderName}';
}

/// Every secret you hid or received, newest first. The page scrolls as one.
class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(vaultProvider);
    final pending = items.where((i) => !i.opened).length;
    return PvPage(
      key: PvKeys.vault,
      header: PvHeader(
        leading: BackSquare(onPressed: context.back),
        title: 'Bóveda',
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Stat(value: items.length, label: 'secretos'),
              ),
              const SizedBox(width: PvSpace.s),
              Expanded(
                child: _Stat(value: pending, label: 'sin abrir'),
              ),
            ],
          ),
          const SizedBox(height: PvSpace.l),
          if (items.isEmpty)
            Expanded(
              child: Column(
                key: PvKeys.vaultEmpty,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const StatusMark(icon: PixelIcons.vault, tone: PvColors.inkMuted),
                  const SizedBox(height: PvSpace.l),
                  Text('Aún no hay secretos aquí.', style: PvType.body),
                ],
              ),
            )
          else
            for (var row = 0; row < (items.length / 2).ceil(); row++) ...[
              if (row > 0) const SizedBox(height: PvSpace.s),
              Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: PvSpace.s),
                    Expanded(
                      child: row * 2 + col < items.length
                          ? _Tile(
                              key: PvKeys.vaultItem(row * 2 + col),
                              item: items[row * 2 + col],
                              onTap: () => context.push(Routes.reveal(items[row * 2 + col].id)),
                            )
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ],
        ],
      ),
      footer: items.isEmpty ? PvButton(label: 'Esconder uno', onPressed: () => context.push(Routes.hide(MediaFormat.image))) : null,
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => PixelBox(
    padding: const EdgeInsets.all(PvSpace.m + 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$value', style: PvType.display),
        Text(label, style: PvType.label.copyWith(color: PvColors.inkMuted)),
      ],
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.item, required this.onTap});

  final VaultItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AspectRatio(
      aspectRatio: 1.15,
      child: PixelBox(
        color: item.opened ? PvColors.surface1 : PvColors.surface2,
        padding: const EdgeInsets.all(PvSpace.m + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(_formatIcons[item.format]!, size: 24, color: item.opened ? PvColors.inkMuted : PvColors.accent),
                const Spacer(),
                if (item.verified) const PixelIcon(PixelIcons.check, size: 14, color: PvColors.accent),
                if (!item.opened) ...[const SizedBox(width: PvSpace.s), Container(width: 8, height: 8, color: PvColors.accent)],
              ],
            ),
            const Spacer(),
            Text(vaultLabel(item), style: PvType.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(item.opened ? 'Abierto' : 'Sin abrir', style: PvType.caption),
          ],
        ),
      ),
    ),
  );
}
