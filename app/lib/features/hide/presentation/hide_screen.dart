import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/hold_button.dart';
import '../../../core/design/widgets/info_sheet.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_field.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/spectrogram.dart';
import '../../../core/motion/bit_stream.dart';
import '../../../core/motion/carrier_view.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/preparing_view.dart';
import '../../../core/motion/scene.dart';
import '../../../core/testing/keys.dart';
import '../../../data/connections_repository.dart';
import '../../../data/settings_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../application/hide_controller.dart';
import '../domain/hide_flow.dart';

const _formatIcons = {MediaFormat.image: PixelIcons.image, MediaFormat.audio: PixelIcons.audio, MediaFormat.video: PixelIcons.video};

/// Each format has its own animation: photo blocks, sound bands, film frames.
const carrierKinds = {MediaFormat.image: CarrierKind.photo, MediaFormat.audio: CarrierKind.audio, MediaFormat.video: CarrierKind.video};

const _lockIcons = {
  LockType.open: PixelIcons.lockOpen,
  LockType.password: PixelIcons.lockKey,
  LockType.recipient: PixelIcons.person,
  LockType.timeLock: PixelIcons.hourglass,
  LockType.shares: PixelIcons.parts,
};

/// Height of the photo frame. The same on every step, so the photo never moves.
const _frameHeight = 196.0;

/// "Esconder" in three gestures: write, turn the lock, hold to seal.
class HideScreen extends ConsumerStatefulWidget {
  const HideScreen({super.key, required this.format, this.to});

  final MediaFormat format;

  /// Connection id to seal "Solo para" (opened from Conectar).
  final String? to;

  @override
  ConsumerState<HideScreen> createState() => _HideScreenState();
}

class _HideScreenState extends ConsumerState<HideScreen> {
  double _seal = 0;

  /// Joins the bit tape and the carrier, so each bit flies between them.
  final _link = BitLink();

  @override
  void initState() {
    super.initState();
    final to = widget.to == null ? null : ref.read(connectionsProvider.notifier).byId(widget.to!);
    if (to != null) Future.microtask(() => ref.read(hideControllerProvider(widget.format).notifier).startFor(to));
  }

  @override
  Widget build(BuildContext context) {
    final provider = hideControllerProvider(widget.format);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    return PvPage(
      key: PvKeys.hide,
      header: PvHeader(
        leading: BackSquare(onPressed: context.back),
        trailing: [
          SizedBox(
            width: 3 * 40 + 2 * PvSpace.xs,
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: PvSpace.xs),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 8,
                      color: i < s.step.index || s.step == HideStep.done
                          ? PvColors.accent
                          : i == s.step.index
                          ? PvColors.ink
                          : PvColors.surface3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      body: BitStage(
        link: _link,
        bits: s.step == HideStep.seal ? s.plan?.written ?? const [] : const [],
        mode: BitDirection.seal,
        p: _seal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _frameHeight,
              child: _Photo(state: s, seal: _seal, link: _link, onPick: s.step == HideStep.message ? c.pickPhoto : null),
            ),
            const SizedBox(height: PvSpace.l),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: KeyedSubtree(key: ValueKey(s.step), child: _body(s, c)),
            ),
            if (s.error != null) ...[const SizedBox(height: PvSpace.m), Text(s.error!, style: PvType.label.copyWith(color: PvColors.sand))],
          ],
        ),
      ),
      footer: _actions(s, c),
    );
  }

  Widget _body(HideState s, HideController c) => switch (s.step) {
    HideStep.message => _MessageStep(state: s, onChanged: c.setMessage),
    HideStep.lock => _LockStep(state: s, controller: c),
    HideStep.seal => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Mantén para sellar', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        PixelBox(
          color: PvColors.surface1,
          padding: const EdgeInsets.all(PvSpace.m + 2),
          child: BitTape(
            key: PvKeys.sealTape,
            bits: s.plan?.written ?? const [],
            mode: BitDirection.seal,
            p: _seal,
            link: _link,
            child: Text(s.message, style: PvType.body),
          ),
        ),
        const SizedBox(height: PvSpace.s),
        Text(
          sealCaption(s, _seal),
          key: PvKeys.sealCount,
          style: PvType.label.copyWith(color: PvColors.inkMuted),
        ),
        if (s.busy && s.format == MediaFormat.video) ...[
          const SizedBox(height: PvSpace.xs),
          Text('Si el video es largo, tarda un poco más.', style: PvType.label.copyWith(color: PvColors.inkMuted)),
        ],
      ],
    ),
    HideStep.done => _DoneStep(state: s),
  };

  Widget _actions(HideState s, HideController c) => switch (s.step) {
    HideStep.message || HideStep.lock => PvButton(key: PvKeys.hideNext, label: 'Siguiente', onPressed: s.canAdvance ? c.next : null),
    HideStep.seal => HoldButton(
      key: PvKeys.sealHold,
      seconds: PvMotion.sealSeconds,
      enabled: !s.busy,
      onProgress: (p) {
        if (p > 0) c.startWriting();
        setState(() => _seal = p);
      },
      onComplete: c.seal,
      labelFor: (p, holding) => p == 0
          ? 'Mantén presionado'
          : p >= 1
          ? 'Sellando…'
          : (holding ? 'Sellando ${(p * 100).round()} %' : 'En pausa · ${(p * 100).round()} %'),
    ),
    HideStep.done => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PvButton(
          key: PvKeys.sealedShare,
          label: 'Compartir',
          leading: const PixelIcon(PixelIcons.share, size: 16, color: PvColors.bg),
          onPressed: c.share,
        ),
        const SizedBox(height: PvSpace.s),
        Row(
          children: [
            Expanded(
              child: PvButton(key: PvKeys.sealedSave, label: 'Guardar', tone: PvButtonTone.secondary, onPressed: c.save),
            ),
            const SizedBox(width: PvSpace.s),
            Expanded(
              child: PvButton(key: PvKeys.sealedVault, label: 'Bóveda', tone: PvButtonTone.secondary, onPressed: () => context.go(Routes.vault)),
            ),
            const SizedBox(width: PvSpace.s),
            Expanded(
              child: PvButton(key: PvKeys.sealedHome, label: 'Inicio', tone: PvButtonTone.secondary, onPressed: () => context.go(Routes.home)),
            ),
          ],
        ),
      ],
    ),
  };
}

/// What the seal is doing, in numbers the engine gave: how many bits the
/// message became and how many are in.
String sealCaption(HideState s, double p) {
  if (s.busy) return 'Guardando el mensaje dentro ${s.format.ofThe}…';
  final n = s.plan?.written.length;
  if (n == null) return 'Si sueltas, se pausa.';
  if (p <= 0) return 'Tu mensaje cifrado son $n bits. Mantén para escribirlos.';
  final done = BitTimeline.sealClock(n).head(p).floor().clamp(0, n);
  return done >= n ? 'Los $n bits están dentro.' : 'Bit $done de $n. Si sueltas, se pausa.';
}

class _Photo extends StatelessWidget {
  const _Photo({required this.state, required this.seal, required this.link, required this.onPick});

  final HideState state;
  final double seal;
  final BitLink link;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final sealing = s.step == HideStep.seal || s.step == HideStep.done;
    final preparing = s.busy && s.step == HideStep.message;
    final clip = s.clip;
    final label = s.format.pickLabel(chosen: s.hasPhoto);
    return Semantics(
      identifier: semanticsId(PvKeys.hidePick),
      button: onPick != null,
      label: label,
      child: GestureDetector(
        key: PvKeys.hidePick,
        onTap: onPick,
        child: ClipPath(
          clipper: const PixelClipper(4),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CarrierView(
                photo: s.preview,
                backdrop: clip == null ? null : Spectrogram(levels: clip.spectrum, columns: clip.columns, rows: clip.rows),
                kind: carrierKinds[s.format]!,
                spectrum: clip == null ? null : SpectrumLevels(clip.spectrum, clip.columns, clip.rows),
                mode: sealing ? CarrierMode.seal : CarrierMode.still,
                progress: s.step == HideStep.done ? 1 : seal,
                working: s.busy && s.step == HideStep.seal,
                done: s.step == HideStep.done,
                scene: CarrierScene(map: s.plan?.map, written: s.plan?.written, width: s.mediaWidth, height: s.mediaHeight, frames: s.frames, clip: clip),
                link: link,
              ),
              if (preparing)
                PreparingView(key: PvKeys.hideLoading, kind: carrierKinds[s.format]!, label: s.format.preparing)
              else if (onPick != null)
                Align(
                  alignment: s.hasPhoto ? Alignment.bottomLeft : Alignment.center,
                  child: Container(
                    margin: const EdgeInsets.all(PvSpace.s),
                    padding: const EdgeInsets.symmetric(horizontal: PvSpace.m, vertical: PvSpace.xs + 2),
                    color: PvColors.bg,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PixelIcon(_formatIcons[s.format]!, size: 14, color: PvColors.accent),
                        const SizedBox(width: PvSpace.s),
                        Text(label, style: PvType.label),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageStep extends ConsumerWidget {
  const _MessageStep({required this.state, required this.onChanged});

  final HideState state;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    final name = ref.watch(settingsProvider.select((x) => x.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Qué quieres esconder?', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        PvField(key: PvKeys.hideMessage, hint: 'Escribe tu secreto', onChanged: onChanged, multiline: true),
        const SizedBox(height: PvSpace.s),
        Text(
          s.hasPhoto ? 'Te quedan ${s.remaining} letras' : 'Toca el recuadro para elegir ${s.format.the}.',
          style: PvType.label.copyWith(color: s.remaining < 0 && s.hasPhoto ? PvColors.sand : PvColors.inkMuted),
        ),
        if (name.isNotEmpty) ...[const SizedBox(height: PvSpace.xs), Text('Va firmado como $name.', style: PvType.label.copyWith(color: PvColors.inkMuted))],
      ],
    );
  }
}

class _LockStep extends ConsumerWidget {
  const _LockStep({required this.state, required this.controller});

  final HideState state;
  final HideController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state, c = controller;
    final on = s.lock.available;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Gira el candado', style: PvType.title),
        const SizedBox(height: PvSpace.m),
        Row(
          children: [
            _Arrow(key: PvKeys.lockPrev, icon: PixelIcons.arrowLeft, flip: false, onTap: () => c.rotateLock(-1)),
            const SizedBox(width: PvSpace.s),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: PixelBox(
                  key: ValueKey(s.lockIndex),
                  color: on ? PvColors.accent : PvColors.surface2,
                  padding: const EdgeInsets.symmetric(horizontal: PvSpace.l, vertical: PvSpace.m),
                  // Grows with the text: the summary may wrap on narrow phones.
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 88 - 2 * PvSpace.m),
                    child: Row(
                      children: [
                        PixelIcon(_lockIcons[s.lock.type]!, size: 32, color: on ? PvColors.bg : PvColors.inkMuted),
                        const SizedBox(width: PvSpace.m),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.lock.name,
                                key: PvKeys.lockName,
                                style: PvType.heading.copyWith(color: on ? PvColors.bg : PvColors.ink),
                              ),
                              const SizedBox(height: 2),
                              Text(s.lock.summary, style: PvType.label.copyWith(color: on ? PvColors.bg : PvColors.inkMuted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: PvSpace.s),
            _Arrow(key: PvKeys.lockNext, icon: PixelIcons.arrowLeft, flip: true, onTap: () => c.rotateLock(1)),
          ],
        ),
        if (s.lock.type == LockType.password) ...[
          const SizedBox(height: PvSpace.m),
          PvField(key: PvKeys.lockHint, hint: 'Pista (se ve sin abrir)', onChanged: c.setHint),
          const SizedBox(height: PvSpace.s),
          PvField(key: PvKeys.lockPassword, hint: 'Respuesta (la clave)', onChanged: c.setPassword, obscure: true),
        ],
        if (s.lock.type == LockType.recipient) ...[const SizedBox(height: PvSpace.m), _RecipientPicker(state: s, controller: c)],
        if (s.lock.type == LockType.timeLock) ...[const SizedBox(height: PvSpace.m), _TimePicker(state: s, controller: c)],
        if (on) ...[
          const SizedBox(height: PvSpace.s),
          Text(
            s.remaining < 0 ? 'Con este candado el mensaje no cabe.' : 'Te quedan ${s.remaining} letras',
            style: PvType.label.copyWith(color: s.remaining < 0 ? PvColors.sand : PvColors.inkMuted),
          ),
        ],
      ],
    );
  }
}

class _RecipientPicker extends ConsumerWidget {
  const _RecipientPicker({required this.state, required this.controller});

  final HideState state;
  final HideController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(connectionsProvider);
    if (people.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Primero conéctate con alguien: escanea su código.', style: PvType.body.copyWith(color: PvColors.inkMuted)),
          const SizedBox(height: PvSpace.m),
          PvButton(key: PvKeys.lockConnect, label: 'Conectar', tone: PvButtonTone.secondary, onPressed: () => context.push(Routes.connect)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Para quién?', style: PvType.label.copyWith(color: PvColors.inkMuted)),
        const SizedBox(height: PvSpace.s),
        Wrap(
          spacing: PvSpace.s,
          runSpacing: PvSpace.s,
          children: [
            for (var i = 0; i < people.length; i++)
              _Chip(
                key: PvKeys.lockTo(i),
                label: people[i].name,
                selected: state.recipient?.id == people[i].id,
                onTap: () => controller.chooseRecipient(people[i]),
              ),
          ],
        ),
      ],
    );
  }
}

/// "Tiempo": how long opening takes. The opener's phone does the work.
class _TimePicker extends StatelessWidget {
  const _TimePicker({required this.state, required this.controller});

  final HideState state;
  final HideController controller;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('¿Cuánto debe tardar en abrirse?', style: PvType.label.copyWith(color: PvColors.inkMuted)),
      const SizedBox(height: PvSpace.s),
      Wrap(
        spacing: PvSpace.s,
        runSpacing: PvSpace.s,
        children: [
          for (var i = 0; i < timeOptions.length; i++)
            _Chip(
              key: PvKeys.lockTime(i),
              label: timeOptions[i].label,
              icon: PixelIcons.hourglass,
              selected: state.timeIndex == i,
              onTap: () => controller.chooseTime(i),
            ),
        ],
      ),
      const SizedBox(height: PvSpace.s),
      Text(
        'Quien lo abra espera ${state.time.label} con la app abierta, en un celular como el tuyo. Nadie puede apurarlo.',
        style: PvType.label.copyWith(color: PvColors.inkMuted),
      ),
    ],
  );
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap, this.icon = PixelIcons.person});

  final String label;
  final List<List<int>> icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: PixelBox(
        color: selected ? PvColors.accent : PvColors.surface2,
        height: PvSpace.touch,
        padding: const EdgeInsets.symmetric(horizontal: PvSpace.m + 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(selected ? PixelIcons.check : icon, size: 14, color: selected ? PvColors.bg : PvColors.accent),
            const SizedBox(width: PvSpace.s),
            Text(label, style: PvType.label.copyWith(color: selected ? PvColors.bg : PvColors.ink)),
          ],
        ),
      ),
    ),
  );
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.state});

  final HideState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final report = s.survival;
    final to = s.lock.type == LockType.recipient ? s.recipient?.name : null;
    return Column(
      key: PvKeys.sealed,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Sellado.', style: PvType.title),
        const SizedBox(height: PvSpace.s),
        Text(
          to == null
              ? '${s.format.sameAsBefore}, pero ahora guarda tu secreto. Ya está en tu bóveda.'
              : 'Solo el celular de $to puede abrirlo. Ya está en tu bóveda.',
          style: PvType.body.copyWith(color: PvColors.inkMuted),
        ),
        const SizedBox(height: PvSpace.l),
        Row(
          children: [
            Expanded(child: Text('Qué sobrevive', style: PvType.heading)),
            InfoButton(title: 'Qué sobrevive', items: _survivalInfo(s.format)),
          ],
        ),
        const SizedBox(height: PvSpace.s),
        if (report == null)
          Text('Probando cada app…', style: PvType.label.copyWith(color: PvColors.inkMuted))
        else ...[
          for (var row = 0; row < (report.length / 2).ceil(); row++) ...[
            if (row > 0) const SizedBox(height: PvSpace.s),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: PvSpace.s),
                    Expanded(child: row * 2 + col < report.length ? _SurvivalCell(report[row * 2 + col], s.format) : const SizedBox()),
                  ],
                ],
              ),
            ),
          ],
          if (report.any((r) => r.verdict != ShareVerdict.survives)) ...[
            const SizedBox(height: PvSpace.m),
            Text(s.format.sendAsFile, style: PvType.label.copyWith(color: PvColors.inkMuted)),
          ],
        ],
        if (s.notice != null) ...[
          const SizedBox(height: PvSpace.m),
          Text(
            s.notice!,
            key: PvKeys.sealedNotice,
            style: PvType.label.copyWith(color: PvColors.accentLight),
          ),
        ],
      ],
    );
  }
}

List<InfoItem> _survivalInfo(MediaFormat format) => switch (format) {
  MediaFormat.image => const [
    InfoItem('Lo medimos de verdad', 'Pasamos tu foto por lo que hace cada app (achicar y comprimir) y buscamos el secreto otra vez.'),
    InfoItem('Como archivo, llega intacta', 'Por correo, AirDrop o "documento" en WhatsApp y Telegram la foto no cambia.'),
    InfoItem('Recortar la rompe', 'Si alguien recorta o achica la foto, el secreto se pierde.'),
  ],
  MediaFormat.audio => const [
    InfoItem('Lo medimos de verdad', 'Comprimimos tu audio como lo hace cada app con las notas de voz y buscamos el secreto otra vez.'),
    InfoItem('Como archivo, llega intacto', 'Por correo, AirDrop o "documento" en WhatsApp y Telegram el audio no cambia.'),
    InfoItem('Cortarlo lo rompe', 'Si alguien corta el comienzo del audio, el secreto se pierde.'),
  ],
  MediaFormat.video => const [
    InfoItem('Lo medimos de verdad', 'Volvemos a comprimir tu video como lo hace cada app y buscamos el secreto otra vez.'),
    InfoItem('Como archivo, llega intacto', 'Por correo, AirDrop o "documento" en WhatsApp y Telegram el video no cambia.'),
    InfoItem('Recortar lo rompe', 'Si alguien recorta, achica o corta el video, el secreto se pierde.'),
  ],
};

/// One channel: name and verdict on two even lines, same size for all four.
class _SurvivalCell extends StatelessWidget {
  const _SurvivalCell(this.r, this.format);

  final ChannelSurvival r;
  final MediaFormat format;

  @override
  Widget build(BuildContext context) {
    final ok = r.verdict == ShareVerdict.survives;
    final name = switch (r.channel) {
      ShareChannel.whatsApp => 'WhatsApp',
      ShareChannel.telegram => 'Telegram',
      ShareChannel.instagram => 'Instagram',
      ShareChannel.direct => 'Archivo',
    };
    final it = format == MediaFormat.image ? 'La' : 'Lo';
    final detail = switch (r.verdict) {
      ShareVerdict.survives => r.channel == ShareChannel.direct ? (format == MediaFormat.image ? 'Llega intacta' : 'Llega intacto') : 'Sobrevive',
      ShareVerdict.resized => '$it achica',
      ShareVerdict.compressed => '$it comprime',
    };
    return PixelBox(
      key: PvKeys.survival(r.channel.name),
      color: PvColors.surface1,
      padding: const EdgeInsets.all(PvSpace.m),
      child: Row(
        children: [
          PixelIcon(ok ? PixelIcons.check : PixelIcons.cross, size: 16, color: ok ? PvColors.accent : PvColors.sand),
          const SizedBox(width: PvSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: PvType.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  detail,
                  style: PvType.caption.copyWith(color: ok ? PvColors.inkMuted : PvColors.sand),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({super.key, required this.icon, required this.flip, required this.onTap});

  final List<List<int>> icon;
  final bool flip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: flip ? 'Siguiente candado' : 'Candado anterior',
    child: GestureDetector(
      onTap: onTap,
      child: PixelBox(
        step: 2,
        width: PvSpace.touch,
        height: 88,
        child: Center(
          child: Transform.flip(flipX: flip, child: PixelIcon(icon, size: 14)),
        ),
      ),
    ),
  );
}
