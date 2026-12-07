import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/mascot/vix_sprite.dart';
import '../../../core/testing/keys.dart';
import '../../../data/settings_repository.dart';
import '../../../engine/engine_gateway.dart';

class _Scene {
  const _Scene(this.title, this.body, this.mood);

  final String title;
  final String body;
  final VixMood mood;
}

const _scenes = [
  _Scene('Una foto puede guardar un secreto.', 'Se ve igual que siempre. Nadie nota que lleva algo adentro.', VixMood.curious),
  _Scene('Escribe algo y desaparece adentro.', 'PixelVault cifra tu mensaje y lo reparte entre los píxeles, las frecuencias o los cuadros.', VixMood.shy),
  _Scene('Tú eliges el candado.', 'Libre, con clave, solo para alguien, con tiempo o en partes entre amigos.', VixMood.idle),
  _Scene('Quien lo recibe, lo revela.', 'Mantiene el dedo y ve cómo aparece. Se comparte por cualquier app, sin servidores.', VixMood.happy),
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
    return PvScaffold(
      child: Column(
        key: PvKeys.onboarding,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              const Spacer(),
              GestureDetector(
                key: PvKeys.onboardingSkip,
                onTap: () => _finish(Routes.home),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('Saltar', style: PvType.label.copyWith(color: PvColors.inkMuted)),
                ),
              ),
            ],
          ),
          const Spacer(),
          Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeOutCubic,
              child: VixSprite(key: ValueKey(scene.mood), mood: scene.mood, size: 180),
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
          const SizedBox(height: PvSpace.xl),
          if (!last) PvButton(key: PvKeys.onboardingNext, label: 'Siguiente', onPressed: () => setState(() => _step++)),
          if (last) ...[
            PvButton(key: PvKeys.onboardingStart, label: 'Esconder mi primer secreto', onPressed: () => _finish(Routes.hide(MediaFormat.image))),
            const SizedBox(height: PvSpace.s),
            PvButton(label: 'Ir al prisma', tone: PvButtonTone.secondary, onPressed: () => _finish(Routes.home)),
          ],
          const SizedBox(height: PvSpace.l),
        ],
      ),
    );
  }
}
