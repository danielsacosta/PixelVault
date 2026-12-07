import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/mascot/vix_sprite.dart';
import '../../../core/testing/keys.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';

const _formatIcons = {MediaFormat.image: PixelIcons.image, MediaFormat.audio: PixelIcons.audio, MediaFormat.video: PixelIcons.video};

/// Every secret you hid or received, newest first.
class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(vaultProvider);
    final pending = items.where((i) => !i.opened).length;
    return PvScaffold(
      child: Column(
        key: PvKeys.vault,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackSquare(onPressed: () => context.pop()),
              const SizedBox(width: PvSpace.m),
              Text('Bóveda', style: PvType.title),
            ],
          ),
          const SizedBox(height: PvSpace.l),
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
          Expanded(
            child: items.isEmpty
                ? Column(
                    key: PvKeys.vaultEmpty,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const VixSprite(mood: VixMood.sleep, size: 120),
                      const SizedBox(height: PvSpace.l),
                      Text('Aún no hay secretos aquí.', style: PvType.body),
                      const SizedBox(height: PvSpace.l),
                      PvButton(label: 'Esconder uno', onPressed: () => context.push(Routes.hide(MediaFormat.image))),
                    ],
                  )
                : GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: PvSpace.s,
                    crossAxisSpacing: PvSpace.s,
                    childAspectRatio: 1.1,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        _Tile(key: PvKeys.vaultItem(i), item: items[i], onTap: () => context.push(Routes.reveal(items[i].id))),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => PixelBox(
    padding: const EdgeInsets.all(14),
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
    child: PixelBox(
      color: item.opened ? PvColors.surface1 : PvColors.surface2,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(_formatIcons[item.format]!, size: 28, color: item.opened ? PvColors.inkMuted : PvColors.accent),
              const Spacer(),
              if (!item.opened) Container(width: 8, height: 8, color: PvColors.accent),
            ],
          ),
          const Spacer(),
          Text(item.from == 'Tú' ? 'Tuyo' : 'De ${item.from}', style: PvType.label),
          Text(item.opened ? 'Abierto' : 'Sin abrir', style: PvType.caption.copyWith(color: PvColors.inkMuted)),
        ],
      ),
    ),
  );
}
