import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/status_mark.dart';
import '../../../core/motion/carrier_view.dart';
import '../../../core/motion/motion.dart';
import '../../../core/testing/keys.dart';
import '../../../data/settings_repository.dart';
import '../../../engine/engine_gateway.dart';

class _Scene {
  const _Scene(this.title, this.body, this.mode);

  final String title;
  final String body;

  /// What the picture shows; null shows the lock instead.
  final CarrierMode? mode;
}

const _scenes = [
  _Scene('Una foto puede guardar un secreto.', 'Se ve igual que siempre. Nadie nota que lleva algo adentro.', CarrierMode.still),
  _Scene('Escribe algo y desaparece adentro.', 'PixelVault cifra tu mensaje y lo reparte entre los bloques de la foto.', CarrierMode.seal),
  _Scene('Tú eliges el candado.', 'Libre, con clave, solo para alguien o con tiempo. En partes, pronto.', null),
  _Scene('Quien lo recibe, lo revela.', 'Mantiene el dedo y ve cómo aparece. Se comparte por cualquier app, sin servidores.', CarrierMode.reveal),
];

/// First-launch welcome: four animated scenes, skippable.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;

  void _finish(String route) {
    ref.read(settingsProvider.notifier).completeOnboarding();
    context.go(Routes.home);
    if (route != Routes.home) context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scenes[_step];
    final last = _step == _scenes.length - 1;
    return PvPage(
      key: PvKeys.onboarding,
      header: PvHeader(
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _scenes.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.only(right: 6),
                width: i == _step ? 32 : 12,
                height: 8,
                color: i <= _step ? PvColors.accent : PvColors.surface3,
              ),
          ],
        ),
        trailing: [
          Semantics(
            identifier: semanticsId(PvKeys.onboardingSkip),
            button: true,
            child: GestureDetector(
              key: PvKeys.onboardingSkip,
              behavior: HitTestBehavior.opaque,
              onTap: () => _finish(Routes.home),
              child: SizedBox(
                height: PvSpace.touch,
                child: Center(
                  child: Text('Saltar', style: PvType.label.copyWith(color: PvColors.inkMuted)),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          SizedBox(
            height: 220,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeOutCubic,
              child: _Picture(key: ValueKey(_step), mode: scene.mode),
            ),
          ),
          const Spacer(),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Column(
              key: ValueKey(_step),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(scene.title, style: PvType.title),
                const SizedBox(height: PvSpace.m),
                Text(scene.body, style: PvType.body.copyWith(color: PvColors.inkMuted)),
              ],
            ),
          ),
        ],
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!last) PvButton(key: PvKeys.onboardingNext, label: 'Siguiente', onPressed: () => setState(() => _step++)),
          if (last) ...[
            PvButton(key: PvKeys.onboardingStart, label: 'Esconder mi primer secreto', onPressed: () => _finish(Routes.hide(MediaFormat.image))),
            const SizedBox(height: PvSpace.s),
            PvButton(label: 'Ir al prisma', tone: PvButtonTone.secondary, onPressed: () => _finish(Routes.home)),
          ],
        ],
      ),
    );
  }
}

/// The scene's picture: the real carrier animation, looping, on the empty frame.
class _Picture extends StatefulWidget {
  const _Picture({super.key, required this.mode});

  final CarrierMode? mode;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void initState() {
    super.initState();
    if (PvMotion.ambient) {
      _loop.repeat();
    } else {
      _loop.value = 0.5;
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    if (mode == null) {
      return const Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusMark(icon: PixelIcons.lockOpen),
              SizedBox(width: PvSpace.m),
              StatusMark(icon: PixelIcons.lockKey),
              SizedBox(width: PvSpace.m),
              StatusMark(icon: PixelIcons.person),
            ],
          ),
        ),
      );
    }
    return ClipPath(
      clipper: const PixelClipper(6),
      child: AnimatedBuilder(
        animation: _loop,
        builder: (_, _) => CarrierView(photo: null, mode: mode, progress: smooth(_loop.value)),
      ),
    );
  }
}
