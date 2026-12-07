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

class _HomeScreenState extends ConsumerState<HomeScreen> with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6));
  double _t = 0;
  bool _open = false;

  /// One timeline for the whole transition: 0 closed, 1 open. Reversible at
  /// any moment, so tapping again mid-way turns back without a jump.
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_morphMs / PvMotion.speed).round()),
  );

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _morph.forward() : _morph.reverse();
  }

  @override
  void initState() {
    super.initState();
    if (PvMotion.ambient) _ticker.start();
  }

  @override
  void dispose() {
    _morph.dispose();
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
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(animation: _morph, builder: (_, _) => _stage(box.biggest, items)),
            ),
          ),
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
    final v = _morph.value;
    final c = Offset(size.width / 2, size.height * 0.46);
    Offset polar(double deg, double r) => c + Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) * r;
    final radius = math.min(128.0, size.width / 2 - 70);
    final bump = math.sin(math.pi * v); // 0 at rest, 1 mid-way
    const diagonals = [-135.0, -45.0, 135.0, 45.0];

    // The prism breathes in, then settles a little bigger when open.
    final prismSize = lerp(104, 120, smooth(segment(v, 0.15, 0.85))) - 10 * math.sin(math.pi * segment(v, 0, 0.35));

    final petals = [
      for (final (i, (f, deg)) in [(MediaFormat.image, -90.0), (MediaFormat.audio, 150.0), (MediaFormat.video, 30.0)].indexed) (f, deg, petalPath(v, i)),
    ];

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: Rect.fromCircle(center: c, radius: radius + 18),
          child: Center(
            child: PrismHalo(t: _t, radius: lerp(radius, radius - 16, smooth(v)), wave: v > 0 && v < 1 ? v : 0),
          ),
        ),
        // Pixel trails behind the options while they travel.
        if (v > 0 && v < 1)
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _Trails([for (final (_, deg, e) in petals) (c, deg, radius + 40, e)]))),
          ),
        // What you received spirals into the prism as it opens.
        if (v < 1)
          for (var i = 0; i < items.length; i++)
            () {
              final k = smooth(segment(v, 0.04 * i, 0.5 + 0.04 * i));
              final deg = diagonals[i] + 70 * k;
              final r = lerp(radius + 44, 24, k);
              return Positioned.fromRect(
                rect: Rect.fromCenter(center: polar(deg, r) + Offset(0, 12 * (1 - k)), width: 96, height: 84),
                child: IgnorePointer(
                  ignoring: v > 0.3,
                  child: Opacity(
                    opacity: 1 - k,
                    child: Transform.scale(
                      scale: lerp(1, 0.3, k),
                      child: _OrbitItem(item: items[i], bob: PvMotion.ambient ? math.sin(_t * 2.4 + i) * 4 * (1 - k) : 0),
                    ),
                  ),
                ),
              );
            }(),
        // The options come out of the prism along a curve, one after another.
        if (v > 0)
          for (final (f, deg, e) in petals)
            Positioned.fromRect(
              rect: Rect.fromCenter(center: petalAt(c, deg, radius + 40, e), width: 84, height: 84),
              child: IgnorePointer(
                ignoring: e < 0.5 || !_open, // tappable once halfway out, never while closing
                child: Opacity(
                  opacity: clamp01(e * 2.2),
                  child: Transform.rotate(
                    angle: (1 - clamp01(e)) * -0.6,
                    child: Transform.scale(
                      scale: lerp(0.25, 1, e),
                      child: _Petal(format: f),
                    ),
                  ),
                ),
              ),
            ),
        Positioned.fromRect(
          rect: Rect.fromCircle(center: c, radius: 75),
          child: Semantics(
            button: true,
            label: _open ? 'Cerrar' : 'Esconder algo',
            child: GestureDetector(
              key: PvKeys.prism,
              onTap: _toggle,
              child: Center(
                child: SizedBox.square(
                  dimension: prismSize,
                  child: PrismMark(size: prismSize, split: bump),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              _Caption(title: 'Toca el prisma para esconder', body: 'Lo que te llega orbita a su alrededor', show: 1 - smooth(segment(v, 0, 0.45))),
              _Caption(title: '¿Dónde lo escondes?', body: 'Toca el prisma otra vez para cerrar', show: smooth(segment(v, 0.45, 1))),
            ],
          ),
        ),
      ],
    );
  }
}

/// Length of the open/close transition at normal speed.
const _morphMs = 760;

/// How far option [i] has travelled (0 in the prism, 1 in place, slightly
/// over 1 on the way: a soft overshoot) when the transition is at [v].
double petalPath(double v, int i) {
  final x = segment(v, 0.18 + 0.12 * i, 0.78 + 0.08 * i);
  if (x <= 0) return 0;
  // easeOutBack: arrives a little past its place and settles back.
  const k = 1.4;
  final y = x - 1;
  return 1 + (k + 1) * y * y * y + k * y * y;
}

/// Where an option travelling to angle [deg] at distance [r] is at progress
/// [e]: it leaves the centre and swings in from behind its final angle.
Offset petalAt(Offset c, double deg, double r, double e) {
  final a = (deg - 55 * (1 - clamp01(e))) * math.pi / 180;
  return c + Offset(math.cos(a), math.sin(a)) * (r * e);
}

/// A few pixels left behind each travelling option, fading with distance.
class _Trails extends CustomPainter {
  _Trails(this.paths);

  final List<(Offset, double, double, double)> paths;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (c, deg, r, e) in paths) {
      if (e <= 0 || e >= 1.05) continue;
      final life = math.sin(math.pi * clamp01(e));
      for (var k = 1; k <= 5; k++) {
        final at = e - k * 0.07;
        if (at <= 0) break;
        final alpha = life * (1 - k / 6);
        final side = 8.0 - k;
        canvas.drawRect(
          Rect.fromCenter(center: petalAt(c, deg, r, at), width: side, height: side),
          Paint()..color = Color.lerp(PvColors.accent, PvColors.accentLight, k / 5)!.withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Trails old) => true;
}

/// One of the two captions under the prism, fading and sliding into place.
class _Caption extends StatelessWidget {
  const _Caption({required this.title, required this.body, required this.show});

  final String title;
  final String body;
  final double show;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Opacity(
      opacity: show,
      child: Transform.translate(
        offset: Offset(0, 8 * (1 - show)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: PvType.heading, textAlign: TextAlign.center),
            const SizedBox(height: PvSpace.s),
            Text(
              body,
              style: PvType.label.copyWith(color: PvColors.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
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
