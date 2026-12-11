import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/hold_button.dart';
import '../../../core/design/widgets/icon_square.dart';
import '../../../core/design/widgets/info_sheet.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_field.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/spectrogram.dart';
import '../../../core/design/widgets/status_mark.dart';
import '../../../core/motion/bit_stream.dart';
import '../../../core/motion/carrier_view.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/scene.dart';
import '../../../core/testing/keys.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../application/reveal_controller.dart';
import '../domain/reveal_timeline.dart';
import '../domain/time_progress.dart';

const _frameHeight = 196.0;

/// Reveal: the user holds and watches the secret come out, step by step.
/// The animation is capped at [revealWaitCap] until the engine answers, and
/// keeps moving while it waits.
class RevealScreen extends ConsumerStatefulWidget {
  const RevealScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends ConsumerState<RevealScreen> {
  final _key = TextEditingController();
  double _p = 0;

  /// Joins the carrier and the bit tape, so each bit read flies to the text.
  final _link = BitLink();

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
      if (status == RevealStatus.deleted) context.back();
    });
    final s = ref.watch(provider);
    // The live item: its request changes when you answer it.
    final item = ref.watch(vaultProvider.select((v) => v.where((i) => i.id == widget.itemId).firstOrNull)) ?? s.item;
    final ready = s.status == RevealStatus.ready;
    final p = ready ? _p : _p.clamp(0.0, revealWaitCap);
    final format = item?.format;
    final frame = format == null ? null : revealFrame(p: p, format: format, data: s.data, tick: (p * 200).floor());
    final done = ready && p >= 0.96;
    final failed = s.status == RevealStatus.failed;
    final clip = s.picture?.clip;
    final time = s.status == RevealStatus.solving ? s.time : null;

    return PvPage(
      key: PvKeys.reveal,
      header: PvHeader(
        leading: BackSquare(onPressed: context.back),
        trailing: [
          if (item != null && s.status != RevealStatus.deleted) ...[
            IconSquare(key: PvKeys.revealShare, icon: PixelIcons.share, label: 'Compartir', onPressed: () => ref.read(provider.notifier).share()),
            IconSquare(key: PvKeys.revealDelete, icon: PixelIcons.trash, label: 'Borrar', onPressed: _delete),
          ],
          if (format != null)
            InfoButton(title: 'Cómo funciona', items: [for (var i = 0; i < 4; i++) InfoItem(revealLabels(format)[i], revealCaptions(format)[i])]),
        ],
      ),
      body: failed
          ? _Failure(message: s.error ?? 'No se pudo abrir.')
          : frame == null
          ? const SizedBox()
          : BitStage(
              link: _link,
              bits: s.data?.written ?? const [],
              mode: BitDirection.reveal,
              p: p,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _frameHeight,
                    child: ClipPath(
                      clipper: const PixelClipper(4),
                      child: CarrierView(
                        photo: s.picture?.photo,
                        backdrop: clip == null ? null : Spectrogram(levels: clip.spectrum, columns: clip.columns, rows: clip.rows),
                        kind: switch (format) {
                          MediaFormat.audio => CarrierKind.audio,
                          MediaFormat.video => CarrierKind.video,
                          _ => CarrierKind.photo,
                        },
                        spectrum: clip == null ? null : SpectrumLevels(clip.spectrum, clip.columns, clip.rows),
                        mode: CarrierMode.reveal,
                        progress: p,
                        working: time != null || (!ready && _p >= revealWaitCap),
                        done: done,
                        scene: CarrierScene(
                          map: s.data?.map,
                          written: s.data?.written,
                          width: s.picture?.width ?? 0,
                          height: s.picture?.height ?? 0,
                          frames: s.picture?.frames ?? const [],
                          clip: clip,
                        ),
                        link: _link,
                      ),
                    ),
                  ),
                  if (time != null) ...[const SizedBox(height: PvSpace.l), _TimeBlock(time: time)],
                  const SizedBox(height: PvSpace.l),
                  _Origin(mine: item?.mine ?? false, card: s.data?.sender, toName: item?.toName),
                  const SizedBox(height: PvSpace.m),
                  Text(done ? 'Revelado' : frame.labels[frame.step.clamp(0, 3)], style: PvType.title),
                  const SizedBox(height: PvSpace.m),
                  Row(
                    children: [
                      for (var i = 0; i < 4; i++) ...[
                        if (i > 0) const SizedBox(width: PvSpace.xs),
                        Expanded(
                          child: Container(
                            height: 8,
                            color: PvColors.surface3,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: frame.fills[i],
                              child: Container(color: PvColors.accent),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: PvSpace.s),
                  Text(frame.counter, style: PvType.caption),
                  const SizedBox(height: PvSpace.m),
                  PixelBox(
                    color: PvColors.surface1,
                    padding: const EdgeInsets.all(PvSpace.l - 2),
                    child: BitTape(
                      key: PvKeys.revealTape,
                      bits: s.data?.written ?? const [],
                      mode: BitDirection.reveal,
                      p: p,
                      link: _link,
                      minHeight: 72,
                      child: Text(
                        frame.text.isEmpty ? '· · · · · ·' : frame.text,
                        key: PvKeys.revealMessage,
                        style: PvType.heading.copyWith(color: done ? PvColors.ink : PvColors.accentLight),
                      ),
                    ),
                  ),
                  const SizedBox(height: PvSpace.m),
                  Text(frame.caption, style: PvType.label.copyWith(color: PvColors.inkMuted)),
                  if (item != null && item.request == RequestState.pending && done) ...[const SizedBox(height: PvSpace.l), _RequestBanner(item: item)],
                  if (s.status == RevealStatus.needsKey) ...[
                    const SizedBox(height: PvSpace.l),
                    if (s.hint.isNotEmpty) ...[Text('Pista: ${s.hint}', style: PvType.body), const SizedBox(height: PvSpace.s)],
                    PvField(
                      key: PvKeys.revealKey,
                      controller: _key,
                      hint: 'La clave',
                      obscure: true,
                      onSubmitted: (_) => ref.read(provider.notifier).submitKey(_key.text),
                    ),
                    if (s.error != null) ...[
                      const SizedBox(height: PvSpace.s),
                      Text(
                        s.error!,
                        key: PvKeys.revealError,
                        style: PvType.label.copyWith(color: PvColors.sand),
                      ),
                    ],
                  ],
                ],
              ),
            ),
      footer: failed || frame == null
          ? null
          : s.status == RevealStatus.needsKey
          ? PvButton(key: PvKeys.revealKeySubmit, label: 'Abrir', onPressed: () => ref.read(provider.notifier).submitKey(_key.text))
          : done
          ? PvButton(key: PvKeys.revealReplay, label: 'Ver otra vez', tone: PvButtonTone.secondary, onPressed: () => setState(() => _p = 0))
          : HoldButton(
              key: PvKeys.revealHold,
              seconds: PvMotion.revealSeconds,
              onProgress: (v) => setState(() => _p = v),
              labelFor: (v, holding) => v == 0
                  ? 'Mantén para revelar'
                  : holding
                  ? 'Revelando…'
                  : 'En pausa',
            ),
    );
  }
}

/// "Tiempo": the work this phone still has to do before it opens.
class _TimeBlock extends StatelessWidget {
  const _TimeBlock({required this.time});

  final TimeProgress time;

  @override
  Widget build(BuildContext context) => PixelBox(
    key: PvKeys.revealTime,
    color: PvColors.surface1,
    padding: const EdgeInsets.all(PvSpace.l - 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const PixelIcon(PixelIcons.hourglass, size: 20, color: PvColors.accent),
            const SizedBox(width: PvSpace.m),
            Expanded(child: Text('Abriendo con tiempo', style: PvType.label)),
            Text('${time.percent} %', style: PvType.label.copyWith(color: PvColors.accent)),
          ],
        ),
        const SizedBox(height: PvSpace.m),
        Container(
          height: 8,
          color: PvColors.surface3,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: time.fraction,
            child: Container(color: PvColors.accent),
          ),
        ),
        const SizedBox(height: PvSpace.s),
        Text('${time.remaining}. Si sales, sigue donde quedó.', style: PvType.caption),
      ],
    ),
  );
}

/// Where the secret comes from: "De Ana ✓" when the engine proved it,
/// "Firmado como Ana" when the name is only a claim, or just whose it is.
class _Origin extends StatelessWidget {
  const _Origin({required this.mine, required this.card, this.toName});

  final bool mine;
  final String? toName;
  final SenderCard? card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final verified = c?.verified ?? false;
    final text = mine
        ? (toName == null ? 'Tu secreto' : 'Tu secreto para $toName')
        : c == null
        ? 'Te llegó un secreto'
        : verified
        ? 'De ${c.name}'
        : 'Firmado como ${c.name}';
    return Row(
      key: PvKeys.revealFrom,
      children: [
        PixelIcon(verified ? PixelIcons.check : PixelIcons.person, size: 16, color: verified ? PvColors.accent : PvColors.inkMuted),
        const SizedBox(width: PvSpace.s),
        Expanded(
          child: Text(text, style: PvType.body.copyWith(color: verified ? PvColors.ink : PvColors.inkMuted)),
        ),
        if (verified && !mine) Text('Verificado', style: PvType.caption.copyWith(color: PvColors.accent)),
      ],
    );
  }
}

class _RequestBanner extends StatelessWidget {
  const _RequestBanner({required this.item});

  final VaultItem item;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: PvKeys.revealRequest,
    onTap: () => context.push(Routes.request(item.id)),
    child: PixelBox(
      color: PvColors.surface2,
      padding: const EdgeInsets.all(PvSpace.m + 2),
      child: Row(
        children: [
          const PixelIcon(PixelIcons.person, size: 20, color: PvColors.accent),
          const SizedBox(width: PvSpace.m),
          Expanded(child: Text('${item.senderName} quiere conectar contigo', style: PvType.label)),
          Text('Ver', style: PvType.label.copyWith(color: PvColors.accent)),
        ],
      ),
    ),
  );
}

class _Failure extends StatelessWidget {
  const _Failure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const StatusMark(icon: PixelIcons.cross, tone: PvColors.sand),
      const SizedBox(height: PvSpace.l),
      Text(message, key: PvKeys.revealError, textAlign: TextAlign.center, style: PvType.body),
    ],
  );
}
