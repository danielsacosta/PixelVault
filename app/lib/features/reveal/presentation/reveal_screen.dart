import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/hold_button.dart';
import '../../../core/design/widgets/icon_square.dart';
import '../../../core/design/widgets/info_sheet.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/mascot/vix_sprite.dart';
import '../../../core/motion/motion.dart';
import '../../../core/testing/keys.dart';
import '../application/reveal_controller.dart';
import '../domain/reveal_timeline.dart';

/// Reveal: the user holds and watches the secret come out, step by step.
/// The animation is capped at [revealWaitCap] until the engine answers.
class RevealScreen extends ConsumerStatefulWidget {
  const RevealScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends ConsumerState<RevealScreen> {
  final _key = TextEditingController();
  double _p = 0;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final ok = await showConfirmSheet(
      context,
      title: '¿Borrar este secreto?',
      body: 'Se borra de tu celular. Las copias que ya compartiste siguen existiendo.',
      confirm: 'Borrar',
      confirmKey: PvKeys.revealDeleteConfirm,
    );
    if (ok) await ref.read(revealControllerProvider(widget.itemId).notifier).delete();
  }

  @override
  Widget build(BuildContext context) {
    final provider = revealControllerProvider(widget.itemId);
    ref.listen(provider.select((s) => s.status), (_, status) {
      if (status == RevealStatus.deleted && context.canPop()) context.pop();
    });
    final s = ref.watch(provider);
    final item = s.item;
    final ready = s.status == RevealStatus.ready;
    final p = ready ? _p : _p.clamp(0.0, revealWaitCap);
    final format = item?.format;
    final frame = format == null ? null : revealFrame(p: p, format: format, data: s.data, tick: (p * 200).floor());
    final done = ready && p >= 0.96;

    return PvScaffold(
      child: Column(
        key: PvKeys.reveal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackSquare(onPressed: () => context.pop()),
              const Spacer(),
              if (item != null && s.status != RevealStatus.deleted) ...[
                IconSquare(key: PvKeys.revealShare, icon: PixelIcons.share, label: 'Compartir', onPressed: () => ref.read(provider.notifier).share()),
                const SizedBox(width: PvSpace.s),
                IconSquare(key: PvKeys.revealDelete, icon: PixelIcons.trash, label: 'Borrar', onPressed: _delete),
                const SizedBox(width: PvSpace.s),
              ],
              if (format != null)
                InfoButton(title: 'Cómo funciona', items: [for (var i = 0; i < 4; i++) InfoItem(revealLabels(format)[i], revealCaptions(format)[i])]),
            ],
          ),
          const SizedBox(height: PvSpace.l),
          if (s.status == RevealStatus.failed)
            Expanded(child: _Failure(message: s.error ?? 'No se pudo abrir.'))
          else if (frame != null) ...[
            Text(item!.mine ? 'Tu secreto' : 'Te llegó un secreto', style: PvType.label.copyWith(color: PvColors.inkMuted)),
            const SizedBox(height: PvSpace.xs),
            Text(done ? 'Revelado' : frame.labels[frame.step.clamp(0, 3)], style: PvType.title),
            const SizedBox(height: PvSpace.l),
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                      color: PvColors.surface3,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: frame.fills[i],
                        child: Container(color: PvColors.accent),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: PvSpace.s),
            Text(frame.counter, style: PvType.caption.copyWith(color: PvColors.inkMuted)),
            const SizedBox(height: PvSpace.l),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: PixelBox(
                      color: PvColors.surface1,
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        frame.text.isEmpty ? '· · · · · ·' : frame.text,
                        key: PvKeys.revealMessage,
                        style: PvType.heading.copyWith(color: done ? PvColors.ink : PvColors.accentLight),
                      ),
                    ),
                  ),
                  if (done)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Opacity(
                        opacity: frame.cardOpacity,
                        child: const VixSprite(mood: VixMood.shine, size: 64),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: PvSpace.m),
            Text(frame.caption, style: PvType.label.copyWith(color: PvColors.inkMuted)),
            const SizedBox(height: PvSpace.m),
            if (s.status == RevealStatus.needsKey)
              _KeyPrompt(controller: _key, hint: s.hint, error: s.error, onSubmit: () => ref.read(provider.notifier).submitKey(_key.text)),
            if (s.status != RevealStatus.needsKey && !done)
              HoldButton(
                key: PvKeys.revealHold,
                seconds: PvMotion.revealSeconds,
                onProgress: (v) => setState(() => _p = v),
                labelFor: (v, holding) => v == 0
                    ? 'Mantén para revelar'
                    : holding
                    ? 'Revelando…'
                    : 'En pausa',
              ),
            if (done) PvButton(key: PvKeys.revealReplay, label: 'Ver otra vez', tone: PvButtonTone.secondary, onPressed: () => setState(() => _p = 0)),
          ],
          const SizedBox(height: PvSpace.l),
        ],
      ),
    );
  }
}

class _KeyPrompt extends StatelessWidget {
  const _KeyPrompt({required this.controller, required this.hint, required this.error, required this.onSubmit});

  final TextEditingController controller;
  final String hint;
  final String? error;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (hint.isNotEmpty) Text('Pista: $hint', style: PvType.label),
      const SizedBox(height: PvSpace.s),
      PixelBox(
        color: PvColors.surface1,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: TextField(
          key: PvKeys.revealKey,
          controller: controller,
          obscureText: true,
          style: PvType.body,
          onSubmitted: (_) => onSubmit(),
          decoration: const InputDecoration(border: InputBorder.none, hintText: 'La clave'),
        ),
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: PvSpace.s),
          child: Text(
            error!,
            key: PvKeys.revealError,
            style: PvType.label.copyWith(color: PvColors.sand),
          ),
        ),
      const SizedBox(height: PvSpace.s),
      PvButton(key: PvKeys.revealKeySubmit, label: 'Abrir', onPressed: onSubmit),
    ],
  );
}

class _Failure extends StatelessWidget {
  const _Failure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const VixSprite(mood: VixMood.shy, size: 120),
      const SizedBox(height: PvSpace.l),
      Text(message, key: PvKeys.revealError, textAlign: TextAlign.center, style: PvType.body),
    ],
  );
}
