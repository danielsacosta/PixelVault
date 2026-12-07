import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/motion/motion.dart';
import '../../../core/testing/keys.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import 'prism.dart';

const _icons = {MediaFormat.image: PixelIcons.image, MediaFormat.audio: PixelIcons.audio, MediaFormat.video: PixelIcons.video};

/// "Prisma": tap the prism to hide; what you receive orbits around it.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6));
  double _t = 0;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    if (PvMotion.ambient) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vault = ref.watch(vaultProvider);
    final items = vault.where((i) => !i.opened).take(4).toList();
    final requests = vault.where((i) => i.request == RequestState.pending).length;
    return PvScaffold(
      child: Column(
        key: PvKeys.home,
        children: [
          Row(
            children: [
              Text('PIXELVAULT', style: PvType.heading.copyWith(letterSpacing: 3.6)),
              const Spacer(),
              Semantics(
                button: true,
                label: 'Conectar con amigos',
                child: GestureDetector(
                  key: PvKeys.homeConnect,
                  onTap: () => context.push(Routes.connect),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const PixelBox(
                        step: 2,
                        width: PvSpace.touch,
                        height: PvSpace.touch,
                        child: Center(child: PixelIcon(PixelIcons.person, size: 20, color: PvColors.sand)),
                      ),
                      if (requests > 0)
                        Positioned(
                          right: -6,
                          top: -6,
                          child: PixelBox(
                            key: PvKeys.homeConnectBadge,
                            step: 2,
                            color: PvColors.accent,
                            width: 22,
                            height: 22,
                            child: Center(
                              child: Text('$requests', style: PvType.caption.copyWith(color: PvColors.bg)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Expanded(child: LayoutBuilder(builder: (context, box) => _stage(box.biggest, items))),
          Row(
            children: [
              Expanded(
                child: _BottomButton(key: PvKeys.homeReveal, icon: PixelIcons.scan, label: 'Revelar', onTap: () => context.push(Routes.inbox)),
              ),
              const SizedBox(width: PvSpace.s),
              Expanded(
                child: _BottomButton(key: PvKeys.homeVault, icon: PixelIcons.vault, label: 'Bóveda', onTap: () => context.push(Routes.vault)),
              ),
            ],
          ),
          const SizedBox(height: PvSpace.l),
        ],
      ),
    );
  }

  Widget _stage(Size size, List<VaultItem> items) {
    final c = Offset(size.width / 2, size.height * 0.46);
    Offset at(double deg, double r) => c + Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) * r;
    final radius = math.min(128.0, size.width / 2 - 70);
    const diagonals = [-135.0, -45.0, 135.0, 45.0];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: Rect.fromCircle(center: c, radius: radius + 6),
          child: PrismHalo(t: _t, radius: _open ? radius - 16 : radius),
        ),
        Positioned.fromRect(
          rect: Rect.fromCircle(center: c, radius: 75),
          child: Semantics(
            button: true,
            label: _open ? 'Cerrar' : 'Esconder algo',
            child: GestureDetector(
              key: PvKeys.prism,
              onTap: () => setState(() => _open = !_open),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                  width: _open ? 120 : 104,
                  height: _open ? 120 : 104,
                  child: const PrismMark(),
                ),
              ),
            ),
          ),
        ),
        if (!_open)
          for (var i = 0; i < items.length; i++)
            Positioned.fromRect(
              rect: Rect.fromCenter(center: at(diagonals[i], radius + 44) + const Offset(0, 12), width: 96, height: 84),
              child: _OrbitItem(item: items[i], bob: PvMotion.ambient ? math.sin(_t * 2.4 + i) * 4 : 0),
            ),
        if (_open)
          for (final (f, deg) in [(MediaFormat.image, -90.0), (MediaFormat.audio, 150.0), (MediaFormat.video, 30.0)])
            Positioned.fromRect(
              rect: Rect.fromCenter(center: at(deg, radius + 40), width: 84, height: 84),
              child: _Petal(format: f),
            ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: Column(
            children: [
              Text(_open ? '¿Dónde lo escondes?' : 'Toca el prisma para esconder', style: PvType.heading, textAlign: TextAlign.center),
              const SizedBox(height: PvSpace.s),
              Text(
                _open ? 'Toca el prisma otra vez para cerrar' : 'Lo que te llega orbita a su alrededor',
                style: PvType.label.copyWith(color: PvColors.inkMuted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OrbitItem extends StatelessWidget {
  const _OrbitItem({required this.item, required this.bob});

  final VaultItem item;
  final double bob;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: Offset(0, bob),
      child: GestureDetector(
        onTap: () => context.push(Routes.reveal(item.id)),
        child: Column(
          children: [
            PixelBox(width: 56, height: 56, child: Center(child: PixelIcon(_icons[item.format]!, size: 24))),
            const SizedBox(height: 6),
            Text(item.mine ? 'Tuyo' : 'Nuevo', style: PvType.caption.copyWith(color: PvColors.ink)),
          ],
        ),
      ),
    );
  }
}

class _Petal extends StatelessWidget {
  const _Petal({required this.format});

  final MediaFormat format;

  @override
  Widget build(BuildContext context) {
    final available = format == MediaFormat.image;
    final name = switch (format) {
      MediaFormat.image => 'Foto',
      MediaFormat.audio => 'Audio',
      MediaFormat.video => 'Video',
    };
    return Semantics(
      button: true,
      enabled: available,
      label: available ? name : '$name, pronto',
      child: GestureDetector(
        key: PvKeys.petal(format.name),
        onTap: available ? () => context.push(Routes.hide(format)) : null,
        child: PixelBox(
          color: available ? PvColors.accent : PvColors.surface2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PixelIcon(_icons[format]!, size: 26, color: available ? PvColors.bg : PvColors.inkMuted),
              const SizedBox(height: 6),
              Text(available ? name : 'Pronto', style: PvType.label.copyWith(color: available ? PvColors.bg : PvColors.inkMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomButton extends StatelessWidget {
  const _BottomButton({super.key, required this.icon, required this.label, required this.onTap});

  final List<List<int>> icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: PixelBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PixelIcon(icon, size: 16, color: PvColors.accent),
              const SizedBox(width: PvSpace.s),
              Text(label, style: PvType.body),
            ],
          ),
        ),
      ),
    );
  }
}
