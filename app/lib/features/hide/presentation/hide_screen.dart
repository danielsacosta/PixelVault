import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/hold_button.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/mascot/vix_sprite.dart';
import '../../../core/motion/motion.dart';
import '../../../core/testing/keys.dart';
import '../../../engine/engine_gateway.dart';
import '../application/hide_controller.dart';
import '../domain/hide_flow.dart';

const _lockIcons = {
  LockType.open: PixelIcons.lockOpen,
  LockType.password: PixelIcons.lockKey,
  LockType.recipient: PixelIcons.person,
  LockType.timeLock: PixelIcons.hourglass,
  LockType.shares: PixelIcons.parts,
};

/// "Esconder" in three gestures: write, turn the lock, hold to seal.
class HideScreen extends ConsumerStatefulWidget {
  const HideScreen({super.key, required this.format});

  final MediaFormat format;

  @override
  ConsumerState<HideScreen> createState() => _HideScreenState();
}

class _HideScreenState extends ConsumerState<HideScreen> {
  double _seal = 0;

  @override
  Widget build(BuildContext context) {
    final provider = hideControllerProvider(widget.format);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    final mood = switch (s.step) {
      HideStep.message => VixMood.idle,
      HideStep.lock => VixMood.curious,
      HideStep.seal => VixMood.shy,
      HideStep.done => VixMood.happy,
    };
    return PvScaffold(
      child: Column(
        key: PvKeys.hide,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackSquare(onPressed: () => context.pop()),
              const SizedBox(width: PvSpace.m),
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.only(right: 4),
                    color: i < s.step.index || s.step == HideStep.done
                        ? PvColors.accent
                        : i == s.step.index
                        ? PvColors.ink
                        : PvColors.surface3,
                  ),
                ),
            ],
          ),
          const SizedBox(height: PvSpace.l),
          SizedBox(
            height: 150,
            child: Stack(
              children: [
                Positioned.fill(child: _Preview(glow: s.step == HideStep.done ? 1 : _seal)),
                Positioned(
                  right: 4,
                  top: -6,
                  child: VixSprite(mood: mood, size: 56, opacity: s.step == HideStep.seal ? 1 - 0.85 * _seal : 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: PvSpace.l),
          Expanded(child: SingleChildScrollView(child: _body(s, c))),
          if (s.error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: PvSpace.s),
              child: Text(s.error!, style: PvType.label.copyWith(color: PvColors.sand)),
            ),
          _actions(s, c),
          const SizedBox(height: PvSpace.l),
        ],
      ),
    );
  }

  Widget _body(HideState s, HideController c) => switch (s.step) {
    HideStep.message => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('¿Qué quieres esconder?', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        PixelBox(
          color: PvColors.surface1,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            key: PvKeys.hideMessage,
            onChanged: c.setMessage,
            maxLines: 3,
            style: PvType.body,
            decoration: const InputDecoration(border: InputBorder.none, hintText: 'Escribe tu secreto'),
          ),
        ),
        const SizedBox(height: PvSpace.s),
        Text('Te quedan ${s.remaining} letras', style: PvType.label.copyWith(color: s.remaining < 0 ? PvColors.sand : PvColors.inkMuted)),
      ],
    ),
    HideStep.lock => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Gira el candado', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        Row(
          children: [
            _Arrow(key: PvKeys.lockPrev, label: '‹', onTap: () => c.rotateLock(-1)),
            const SizedBox(width: PvSpace.s),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: PixelBox(
                  key: ValueKey(s.lockIndex),
                  color: s.lock.available ? PvColors.accent : PvColors.surface2,
                  height: 96,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      PixelIcon(_lockIcons[s.lock.type]!, size: 36, color: s.lock.available ? PvColors.bg : PvColors.inkMuted),
                      const SizedBox(width: PvSpace.m),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.lock.name,
                              key: PvKeys.lockName,
                              style: PvType.heading.copyWith(color: s.lock.available ? PvColors.bg : PvColors.ink),
                            ),
                            Text(s.lock.summary, style: PvType.label.copyWith(color: s.lock.available ? PvColors.bg : PvColors.inkMuted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: PvSpace.s),
            _Arrow(key: PvKeys.lockNext, label: '›', onTap: () => c.rotateLock(1)),
          ],
        ),
        if (s.lock.type == LockType.password) ...[
          const SizedBox(height: PvSpace.m),
          _Field(key: PvKeys.lockHint, hint: 'Pista (se ve sin abrir)', onChanged: c.setHint),
          const SizedBox(height: PvSpace.s),
          _Field(key: PvKeys.lockPassword, hint: 'Respuesta (la clave)', onChanged: c.setPassword, obscure: true),
        ],
      ],
    ),
    HideStep.seal => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mantén para sellar', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        PixelBox(
          color: PvColors.surface1,
          padding: const EdgeInsets.all(14),
          child: Text(_scramble(s.message, _seal), style: PvType.body),
        ),
        const SizedBox(height: PvSpace.s),
        Text(s.busy ? 'Guardando el mensaje dentro del archivo…' : 'Si sueltas, se pausa.', style: PvType.label.copyWith(color: PvColors.inkMuted)),
      ],
    ),
    HideStep.done => Column(
      key: PvKeys.sealed,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sellado.', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        Text('Se ve igual que antes, pero ahora guarda tu secreto. Ya está en tu bóveda.', style: PvType.body.copyWith(color: PvColors.inkMuted)),
      ],
    ),
  };

  Widget _actions(HideState s, HideController c) => switch (s.step) {
    HideStep.message || HideStep.lock => PvButton(key: PvKeys.hideNext, label: 'Siguiente', onPressed: s.canAdvance ? c.next : null),
    HideStep.seal => HoldButton(
      key: PvKeys.sealHold,
      seconds: PvMotion.sealSeconds,
      enabled: !s.busy,
      onProgress: (p) => setState(() => _seal = p),
      onComplete: c.seal,
      labelFor: (p, holding) => p == 0
          ? 'Mantén presionado'
          : p >= 1
          ? 'Sellando…'
          : (holding ? 'Sellando ${(p * 100).round()}%' : 'En pausa · ${(p * 100).round()}%'),
    ),
    HideStep.done => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PvButton(label: 'Ver en la bóveda', onPressed: () => context.go(Routes.vault)),
        const SizedBox(height: PvSpace.s),
        PvButton(key: PvKeys.sealedHome, label: 'Volver al prisma', tone: PvButtonTone.secondary, onPressed: () => context.go(Routes.home)),
      ],
    ),
  };

  static String _scramble(String msg, double p) {
    const junk = '01#%&\$?*<>/=+';
    final b = StringBuffer();
    for (var i = 0; i < msg.length; i++) {
      final a = 0.04 + (i / msg.length) * 0.78;
      final t = segment(p, a, a + 0.12);
      b.write(
        msg[i] == ' '
            ? ' '
            : t <= 0
            ? msg[i]
            : t < 1
            ? junk[(i * 5) % junk.length]
            : '·',
      );
    }
    return b.toString();
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.glow});

  final double glow;

  @override
  Widget build(BuildContext context) {
    return PixelBox(
      color: PvColors.surface1,
      child: CustomPaint(painter: _TilesPainter(glow)),
    );
  }
}

class _TilesPainter extends CustomPainter {
  _TilesPainter(this.glow);

  final double glow;
  static const _rows = [0xFF2A2733, 0xFF2A2733, 0xFF38344A, 0xFF4D4763, 0xFF232030, 0xFF19171F, 0xFF211E2B, 0xFF211E2B];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 12, h = size.height / 8;
    for (var r = 0; r < 8; r++) {
      for (var col = 0; col < 12; col++) {
        var base = Color(_rows[r]);
        if ((r == 3 || r == 4) && (col == 5 || col == 6)) base = PvColors.sand;
        final d = Offset(col - 5.5, (r - 3.5) * 1.2).distance;
        final front = glow * 10.5 - 1.5;
        final wave = (front - d).abs() < 1.6 ? 0.85 * (1 - (front - d).abs() / 1.6) : (d < front ? 0.22 : 0.0);
        canvas.drawRect(Rect.fromLTWH(col * w, r * h, w + 0.5, h + 0.5), Paint()..color = Color.lerp(base, PvColors.accent, glow > 0 ? wave : 0)!);
      }
    }
  }

  @override
  bool shouldRepaint(_TilesPainter old) => old.glow != glow;
}

class _Arrow extends StatelessWidget {
  const _Arrow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: PixelBox(
      step: 2,
      width: PvSpace.touch,
      height: 96,
      child: Center(child: Text(label, style: PvType.heading)),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({super.key, required this.hint, required this.onChanged, this.obscure = false});

  final String hint;
  final ValueChanged<String> onChanged;
  final bool obscure;

  @override
  Widget build(BuildContext context) => PixelBox(
    color: PvColors.surface1,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: TextField(
      onChanged: onChanged,
      obscureText: obscure,
      style: PvType.body,
      decoration: InputDecoration(border: InputBorder.none, hintText: hint),
    ),
  );
}
