import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_field.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/status_mark.dart';
import '../../../core/testing/keys.dart';
import '../../../data/settings_repository.dart';
import '../application/request_controller.dart';

/// "Solicitud": whoever sent you a secret with their name asks to connect.
class RequestScreen extends ConsumerStatefulWidget {
  const RequestScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends ConsumerState<RequestScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = requestControllerProvider(widget.itemId);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    final needsName = !ref.watch(settingsProvider.select((x) => x.hasName));
    ref.listen(provider.select((x) => x.status), (_, status) {
      if (status == RequestStatus.accepted || status == RequestStatus.declined) context.back();
    });
    return PvPage(
      key: PvKeys.request,
      header: PvHeader(
        leading: BackSquare(onPressed: context.back),
        title: 'Solicitud',
      ),
      body: s.status == RequestStatus.missing
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const StatusMark(icon: PixelIcons.cross, tone: PvColors.sand),
                const SizedBox(height: PvSpace.l),
                Text('Esta solicitud ya no existe.', style: PvType.body),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: StatusMark(icon: PixelIcons.person)),
                const SizedBox(height: PvSpace.l),
                Text('${s.name} quiere conectar contigo', textAlign: TextAlign.center, style: PvType.title),
                const SizedBox(height: PvSpace.s),
                Text(
                  'Te mandó un secreto con su nombre. Si aceptas, podrás mandarle secretos que solo su celular abre.',
                  textAlign: TextAlign.center,
                  style: PvType.body.copyWith(color: PvColors.inkMuted),
                ),
                const SizedBox(height: PvSpace.l),
                PixelBox(
                  color: PvColors.surface1,
                  padding: const EdgeInsets.all(PvSpace.m + 2),
                  child: Column(
                    children: [
                      Text('Código de seguridad', style: PvType.caption),
                      const SizedBox(height: PvSpace.xs),
                      Text(s.safety, key: PvKeys.requestSafety, style: PvType.title.copyWith(letterSpacing: 2)),
                      const SizedBox(height: PvSpace.xs),
                      Text('Si coincide con el de ${s.name}, es su celular.', textAlign: TextAlign.center, style: PvType.caption),
                    ],
                  ),
                ),
                if (needsName) ...[
                  const SizedBox(height: PvSpace.l),
                  Text('Tu nombre, para que sepa que eres tú:', style: PvType.label),
                  const SizedBox(height: PvSpace.s),
                  PvField(key: PvKeys.connectName, controller: _name, hint: 'Tu nombre'),
                ],
                if (s.nameError != null) ...[const SizedBox(height: PvSpace.s), Text(s.nameError!, style: PvType.label.copyWith(color: PvColors.sand))],
              ],
            ),
      footer: s.status == RequestStatus.missing
          ? null
          : Row(
              children: [
                Expanded(
                  child: PvButton(key: PvKeys.requestDecline, label: 'Ahora no', tone: PvButtonTone.secondary, onPressed: c.decline),
                ),
                const SizedBox(width: PvSpace.s),
                Expanded(
                  child: PvButton(
                    key: PvKeys.requestAccept,
                    label: 'Aceptar',
                    onPressed: () => c.accept(myName: _name.text),
                  ),
                ),
              ],
            ),
    );
  }
}
