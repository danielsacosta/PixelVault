import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/icon_square.dart';
import '../../../core/design/widgets/info_sheet.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pixel_qr.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_field.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/testing/keys.dart';
import '../../../data/connections_repository.dart';
import '../../../data/settings_repository.dart';
import '../../../data/vault_repository.dart';
import '../../../engine/engine_gateway.dart';
import '../application/connect_controller.dart';

const _info = [
  InfoItem('En persona', 'Escanea su código y que escanee el tuyo. Así cada celular guarda la llave del otro.'),
  InfoItem('A distancia', 'Mándale un secreto: lleva tu nombre. Al abrirlo, puede aceptarte.'),
  InfoItem('Solo para', 'Con alguien conectado puedes sellar secretos que solo su celular abre, y sabrá que son tuyos.'),
  InfoItem('Código de seguridad', 'Si los 12 números coinciden en los dos celulares, nadie cambió una llave en el camino.'),
];

/// "Conectar": your name and QR, scan theirs, invite from afar, your people.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _remove(Connection c) async {
    final ok = await showConfirmSheet(
      context,
      title: '¿Quitar a ${c.name}?',
      body: 'Ya no podrás mandarle secretos Solo para. Lo que te mandó sigue en tu bóveda.',
      confirm: 'Quitar',
      confirmKey: PvKeys.connectRemoveConfirm,
    );
    if (ok) await ref.read(connectControllerProvider.notifier).remove(c.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(connectControllerProvider);
    final c = ref.read(connectControllerProvider.notifier);
    final name = ref.watch(settingsProvider.select((x) => x.name));
    final people = ref.watch(connectionsProvider);
    final requests = ref.watch(
      vaultProvider.select(
        (v) => [
          for (final i in v)
            if (i.request == RequestState.pending) i,
        ],
      ),
    );
    final header = PvHeader(
      leading: BackSquare(onPressed: context.back),
      title: 'Conectar',
      trailing: const [InfoButton(title: 'Conectar', items: _info)],
    );

    if (name.isEmpty) {
      return PvPage(
        key: PvKeys.connect,
        header: header,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('¿Cómo te llamas?', style: PvType.title),
            const SizedBox(height: PvSpace.s),
            Text('Tu nombre va en tu código y en tus secretos, para que sepan que son tuyos.', style: PvType.body.copyWith(color: PvColors.inkMuted)),
            const SizedBox(height: PvSpace.l),
            PvField(key: PvKeys.connectName, controller: _name, hint: 'Tu nombre', onSubmitted: c.saveName),
            if (s.nameError != null) ...[const SizedBox(height: PvSpace.s), Text(s.nameError!, style: PvType.label.copyWith(color: PvColors.sand))],
          ],
        ),
        footer: PvButton(key: PvKeys.connectNameSave, label: 'Guardar', onPressed: () => c.saveName(_name.text)),
      );
    }

    final qr = c.qr!;
    return PvPage(
      key: PvKeys.connect,
      header: header,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox(
              width: 220,
              child: PixelQr(key: PvKeys.connectQr, size: qr.size, dark: qr.dark),
            ),
          ),
          const SizedBox(height: PvSpace.m),
          Text(name, textAlign: TextAlign.center, style: PvType.heading),
          Text('Que escanee este código', textAlign: TextAlign.center, style: PvType.caption),
          if (s.notice != null) ...[
            const SizedBox(height: PvSpace.l),
            PixelBox(
              key: PvKeys.connectNotice,
              color: PvColors.surface2,
              padding: const EdgeInsets.all(PvSpace.m + 2),
              child: Row(
                children: [
                  PixelIcon(s.ok ? PixelIcons.check : PixelIcons.info, size: 16, color: s.ok ? PvColors.accent : PvColors.sand),
                  const SizedBox(width: PvSpace.m),
                  Expanded(child: Text(s.notice!, style: PvType.label)),
                ],
              ),
            ),
          ],
          if (requests.isNotEmpty) ...[
            const SizedBox(height: PvSpace.l),
            Text('Quieren conectar', style: PvType.heading),
            const SizedBox(height: PvSpace.s),
            for (var i = 0; i < requests.length; i++) ...[
              if (i > 0) const SizedBox(height: PvSpace.s),
              _Row(
                key: PvKeys.connectRequest(i),
                title: requests[i].senderName ?? '',
                subtitle: 'Te mandó un secreto',
                icon: PixelIcons.person,
                onTap: () => context.push(Routes.request(requests[i].id)),
                trailing: Text('Ver', style: PvType.label.copyWith(color: PvColors.accent)),
              ),
            ],
          ],
          const SizedBox(height: PvSpace.l),
          Text('Tus conexiones', style: PvType.heading),
          const SizedBox(height: PvSpace.s),
          if (people.isEmpty)
            Text('Aún no tienes. Escanea un código o manda un secreto.', style: PvType.body.copyWith(color: PvColors.inkMuted))
          else
            for (var i = 0; i < people.length; i++) ...[
              if (i > 0) const SizedBox(height: PvSpace.s),
              _Row(
                key: PvKeys.connectItem(i),
                title: people[i].name,
                subtitle: '${people[i].inPerson ? 'En persona' : 'A distancia'} · ${c.safetyWith(people[i])}',
                icon: people[i].inPerson ? PixelIcons.check : PixelIcons.person,
                onTap: () => context.push(Routes.hideFor(MediaFormat.image, people[i].id)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconSquare(
                      key: PvKeys.connectSend(i),
                      icon: PixelIcons.lockKey,
                      label: 'Mandar un secreto',
                      onPressed: () => context.push(Routes.hideFor(MediaFormat.image, people[i].id)),
                    ),
                    const SizedBox(width: PvSpace.s),
                    IconSquare(key: PvKeys.connectRemove(i), icon: PixelIcons.trash, label: 'Quitar', onPressed: () => _remove(people[i])),
                  ],
                ),
              ),
            ],
        ],
      ),
      footer: Row(
        children: [
          Expanded(
            child: PvButton(
              key: PvKeys.connectScan,
              label: 'Escanear',
              leading: const PixelIcon(PixelIcons.scan, size: 16, color: PvColors.bg),
              onPressed: () async {
                final code = await context.push<String>(Routes.scan);
                if (code != null) await c.scanned(code);
              },
            ),
          ),
          const SizedBox(width: PvSpace.s),
          Expanded(
            child: PvButton(
              key: PvKeys.connectInvite,
              label: 'Invitar',
              tone: PvButtonTone.secondary,
              onPressed: () => context.push(Routes.hide(MediaFormat.image)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, required this.subtitle, required this.icon, required this.onTap, required this.trailing});

  final String title;
  final String subtitle;
  final List<List<int>> icon;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: PixelBox(
      color: PvColors.surface1,
      padding: const EdgeInsets.all(PvSpace.m),
      child: Row(
        children: [
          PixelIcon(icon, size: 16, color: PvColors.accent),
          const SizedBox(width: PvSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: PvType.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(subtitle, style: PvType.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: PvSpace.s),
          trailing,
        ],
      ),
    ),
  );
}
