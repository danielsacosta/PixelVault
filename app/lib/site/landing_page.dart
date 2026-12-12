import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../core/design/widgets/pixel_box.dart';
import '../core/design/widgets/pixel_icon.dart';
import '../core/design/widgets/prism_mark.dart';
import '../core/design/widgets/pv_button.dart';
import '../core/design/widgets/pv_scaffold.dart';
import '../core/motion/carrier_view.dart';
import '../core/testing/keys.dart';
import 'demo_stage.dart';
import 'releases.dart';

/// Opens a link in a new tab (the web entry passes the real one).
typedef OpenLink = void Function(Uri url);

abstract final class SiteLinks {
  static final repo = Uri.parse('https://github.com/danielsacosta/PixelVault');
  static final releases = Uri.parse('https://github.com/danielsacosta/PixelVault/releases');
  static final license = Uri.parse('https://github.com/danielsacosta/PixelVault/blob/main/LICENSE');
}

/// Wide screens get two columns.
const double siteWide = 920;
const double _maxWidth = 1080;

/// The project's landing page: what PixelVault does, the app's own seal
/// animation for each carrier, why to trust it and its releases.
class LandingPage extends StatefulWidget {
  const LandingPage({super.key, required this.releases, required this.open});

  final List<SiteRelease> releases;
  final OpenLink open;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _downloads = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final releases = widget.releases, open = widget.open;
    final wide = MediaQuery.sizeOf(context).width >= siteWide;
    final downloads = _downloads;
    void toDownloads() {
      final at = downloads.currentContext;
      if (at != null) Scrollable.ensureVisible(at, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    }

    final gap = SizedBox(height: wide ? PvSpace.section : PvSpace.xxl);
    // A web page, not an app screen: like PvPage, the whole page scrolls as
    // one (nothing fixed, no inner scroll), but it does not size itself by
    // intrinsics, which this long page cannot answer exactly.
    return PvScaffold(
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(PvSpace.l, PvSpace.m, PvSpace.l, PvSpace.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Nav(open: open, toDownloads: toDownloads),
                SizedBox(height: wide ? PvSpace.xxl : PvSpace.xl),
                _Hero(wide: wide, latest: releases.where((r) => r.apk != null).firstOrNull, open: open),
                gap,
                _Steps(wide: wide),
                gap,
                _Carriers(wide: wide),
                gap,
                _Trust(wide: wide),
                gap,
                _Downloads(key: downloads, releases: releases, open: open),
                gap,
                _Footer(open: open),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clickable text: violet, with a hand cursor.
class _Link extends StatelessWidget {
  const _Link({required super.key, required this.label, required this.onTap, this.style});

  final String label;
  final VoidCallback onTap;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: Semantics(
      link: true,
      identifier: semanticsId(key),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: PvSpace.s),
          child: Text(label, style: style ?? PvType.label.copyWith(color: PvColors.accentLight)),
        ),
      ),
    ),
  );
}

class _Nav extends StatelessWidget {
  const _Nav({required this.open, required this.toDownloads});

  final OpenLink open;
  final VoidCallback toDownloads;

  @override
  Widget build(BuildContext context) => Row(
    key: PvKeys.siteNav,
    children: [
      const PrismMark(size: 30),
      const SizedBox(width: PvSpace.m),
      Text('PIXELVAULT', style: PvType.heading),
      const Spacer(),
      if (MediaQuery.sizeOf(context).width >= 480) ...[
        _Link(key: PvKeys.siteSection('nav-download'), label: 'Descargar', onTap: toDownloads),
        const SizedBox(width: PvSpace.l),
      ],
      _Link(key: PvKeys.siteSection('nav-code'), label: 'Código', onTap: () => open(SiteLinks.repo)),
    ],
  );
}

class _Title extends StatelessWidget {
  const _Title(this.eyebrow, this.title);

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(eyebrow.toUpperCase(), style: PvType.label.copyWith(color: PvColors.accent, letterSpacing: 2)),
      const SizedBox(height: PvSpace.s),
      Text(title, style: PvType.title),
      const SizedBox(height: PvSpace.l),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.wide, required this.latest, required this.open});

  final bool wide;
  final SiteRelease? latest;
  final OpenLink open;

  @override
  Widget build(BuildContext context) {
    final apk = latest?.apk;
    // On a phone the buttons take the whole width, one under the other.
    final full = MediaQuery.sizeOf(context).width < 600;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ESTEGANOGRAFÍA CIFRADA', style: PvType.label.copyWith(color: PvColors.accent, letterSpacing: 2)),
        const SizedBox(height: PvSpace.m),
        Text('Tu secreto viaja dentro de una foto.', style: wide ? PvType.hero : PvType.display),
        const SizedBox(height: PvSpace.l),
        Text(
          'PixelVault esconde mensajes dentro de fotos, audios y videos. Sin servidor y sin cuentas: '
          'el mensaje va en el archivo, y solo lo abre quien tiene el candado.',
          style: PvType.body.copyWith(color: PvColors.inkMuted),
        ),
        const SizedBox(height: PvSpace.xl),
        Wrap(
          spacing: PvSpace.m,
          runSpacing: PvSpace.m,
          children: [
            SizedBox(
              width: full ? double.infinity : 260,
              child: PvButton(
                key: PvKeys.siteDownload,
                label: apk == null ? 'Ver versiones' : 'Descargar para Android',
                onPressed: () => open(apk?.url ?? SiteLinks.releases),
              ),
            ),
            SizedBox(
              width: full ? double.infinity : 200,
              child: PvButton(key: PvKeys.siteSource, label: 'Ver el código', tone: PvButtonTone.secondary, onPressed: () => open(SiteLinks.repo)),
            ),
          ],
        ),
        const SizedBox(height: PvSpace.m),
        Text(
          apk == null ? 'Android · código abierto (GPL 3.0)' : 'APK · ${apk.size} · versión ${latest!.shortCommit} · ${shortDate(latest!.published)}',
          style: PvType.caption,
        ),
      ],
    );
    const demo = DemoStage(kind: CarrierKind.photo, height: 260);
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          text,
          const SizedBox(height: PvSpace.xl),
          demo,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: text),
        const SizedBox(width: PvSpace.xxl),
        const Expanded(child: demo),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.body, this.number});

  final List<List<int>> icon;
  final String title;
  final String body;
  final int? number;

  @override
  Widget build(BuildContext context) => PixelBox(
    color: PvColors.surface1,
    padding: const EdgeInsets.all(PvSpace.l),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            PixelBox(
              color: PvColors.surface3,
              step: 2,
              padding: const EdgeInsets.all(PvSpace.s),
              child: PixelIcon(icon, size: 20, color: PvColors.accentLight),
            ),
            const Spacer(),
            if (number != null) Text('0$number', style: PvType.heading.copyWith(color: PvColors.surface3)),
          ],
        ),
        const SizedBox(height: PvSpace.m),
        Text(title, style: PvType.heading),
        const SizedBox(height: PvSpace.s),
        Text(body, style: PvType.label.copyWith(color: PvColors.inkMuted)),
      ],
    ),
  );
}

/// Cards in rows of [columns], each row as tall as its tallest card.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final row = children.sublist(i, (i + columns).clamp(0, children.length));
      if (rows.isNotEmpty) rows.add(const SizedBox(height: PvSpace.m));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[if (j > 0) const SizedBox(width: PvSpace.m), Expanded(child: j < row.length ? row[j] : const SizedBox())],
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('steps'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Title('Cómo funciona', 'Tres pasos, todo en tu teléfono.'),
      _Grid(
        columns: wide ? 3 : 1,
        children: const [
          _Card(number: 1, icon: PixelIcons.info, title: 'Escribe', body: 'Escribe tu mensaje y elige la foto, el audio o el video que lo va a llevar.'),
          _Card(
            number: 2,
            icon: PixelIcons.lockKey,
            title: 'Elige el candado',
            body: 'Con clave, solo para una persona que conectaste por QR, o Tiempo: se abre tras un cálculo que no se puede apurar.',
          ),
          _Card(
            number: 3,
            icon: PixelIcons.share,
            title: 'Compártelo',
            body: 'El archivo se ve y suena igual. Envíalo por donde quieras: el mensaje va adentro.',
          ),
        ],
      ),
    ],
  );
}

class _Carriers extends StatefulWidget {
  const _Carriers({required this.wide});

  final bool wide;

  @override
  State<_Carriers> createState() => _CarriersState();
}

class _CarriersState extends State<_Carriers> {
  var _kind = CarrierKind.photo;

  static const _about = {
    CarrierKind.photo: (
      'Foto',
      PixelIcons.image,
      'Un bit en cada bloque de 8 × 8 píxeles, en las frecuencias que la compresión JPEG respeta. '
          'Llega entera por WhatsApp y Telegram enviada como foto.',
    ),
    CarrierKind.audio: (
      'Audio',
      PixelIcons.audio,
      'Cada bit sube o baja la energía de tres bandas de la voz, entre 300 y 2 800 Hz. '
          'Resiste las notas de voz de WhatsApp y Telegram.',
    ),
    CarrierKind.video: (
      'Video',
      PixelIcons.video,
      'El mensaje va en los cuadros clave del comienzo, bloque por bloque; el resto del video queda igual. '
          'Hoy llega entero enviado como archivo.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (_, _, about) = _about[_kind]!;
    final tabs = Wrap(
      spacing: PvSpace.s,
      runSpacing: PvSpace.s,
      children: [
        for (final MapEntry(key: kind, value: (label, icon, _)) in _about.entries)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Semantics(
              button: true,
              selected: kind == _kind,
              identifier: semanticsId(PvKeys.siteCarrier(kind.name)),
              child: GestureDetector(
                key: PvKeys.siteCarrier(kind.name),
                onTap: () => setState(() => _kind = kind),
                child: PixelBox(
                  color: kind == _kind ? PvColors.accent : PvColors.surface2,
                  padding: const EdgeInsets.symmetric(horizontal: PvSpace.l, vertical: PvSpace.m),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PixelIcon(icon, color: kind == _kind ? PvColors.bg : PvColors.ink),
                      const SizedBox(width: PvSpace.s),
                      Text(label, style: PvType.label.copyWith(color: kind == _kind ? PvColors.bg : PvColors.ink)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Title('Tres portadores', 'La misma animación que ves en la app.'),
        tabs,
        const SizedBox(height: PvSpace.l),
        Text(about, style: PvType.body.copyWith(color: PvColors.inkMuted)),
        const SizedBox(height: PvSpace.m),
        Text('Cada bit cae donde el motor lo escribe, en el orden en que lo escribe.', style: PvType.caption),
      ],
    );
    final demo = DemoStage(key: ValueKey(_kind), kind: _kind, height: 240);
    if (!widget.wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          text,
          const SizedBox(height: PvSpace.l),
          demo,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: demo),
        const SizedBox(width: PvSpace.xxl),
        Expanded(child: text),
      ],
    );
  }
}

class _Trust extends StatelessWidget {
  const _Trust({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('trust'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Title('Por qué confiar', 'Nada que tengas que creernos.'),
      _Grid(
        columns: wide ? 3 : 1,
        children: const [
          _Card(icon: PixelIcons.lockOpen, title: 'Sin servidor', body: 'No hay a dónde subir nada: el mensaje solo existe dentro del archivo que envías.'),
          _Card(icon: PixelIcons.person, title: 'Sin cuentas', body: 'No te registras. Tu identidad es una llave que se crea y se queda en tu teléfono.'),
          _Card(icon: PixelIcons.lockKey, title: 'Cifrado probado', body: 'AES-256-GCM, Argon2id y X25519. Reed-Solomon repara lo que la compresión rompe.'),
          _Card(
            icon: PixelIcons.hourglass,
            title: 'Motor en Rust',
            body: 'El cifrado y el procesamiento de la señal corren en un motor en Rust con más del 90 % de cobertura.',
          ),
          _Card(
            icon: PixelIcons.check,
            title: 'Medido, no supuesto',
            body: 'Antes de enviar, la app pasa el archivo por la compresión de cada red y te dice si llega.',
          ),
          _Card(icon: PixelIcons.info, title: 'Código abierto', body: 'Licencia GPL 3.0: puedes leer, compilar y auditar cada línea.'),
        ],
      ),
    ],
  );
}

class _Downloads extends StatelessWidget {
  const _Downloads({super.key, required this.releases, required this.open});

  final List<SiteRelease> releases;
  final OpenLink open;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('downloads'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Title('Descargar', 'Versiones para Android.'),
      if (releases.isEmpty)
        PixelBox(
          color: PvColors.surface1,
          padding: const EdgeInsets.all(PvSpace.l),
          child: Text('Las versiones se publican en GitHub.', style: PvType.body),
        ),
      for (final (i, r) in releases.indexed) ...[if (i > 0) const SizedBox(height: PvSpace.m), _ReleaseCard(release: r, latest: i == 0, open: open)],
      const SizedBox(height: PvSpace.m),
      Text('Android te pide permitir instalar apps de origen desconocido la primera vez.', style: PvType.caption),
      Align(
        alignment: Alignment.centerLeft,
        child: _Link(key: PvKeys.siteReleases, label: 'Todas las versiones en GitHub', onTap: () => open(SiteLinks.releases)),
      ),
    ],
  );
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.release, required this.latest, required this.open});

  final SiteRelease release;
  final bool latest;
  final OpenLink open;

  @override
  Widget build(BuildContext context) {
    final apk = release.apk;
    final facts = [shortDate(release.published), if (release.shortCommit.isNotEmpty) 'commit ${release.shortCommit}', if (apk != null) apk.size].join(' · ');
    return PixelBox(
      color: latest ? PvColors.surface2 : PvColors.surface1,
      padding: const EdgeInsets.all(PvSpace.l),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: PvSpace.l,
        runSpacing: PvSpace.m,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: PvSpace.s,
                runSpacing: PvSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(release.name, style: PvType.heading),
                  if (latest) ...[
                    PixelBox(
                      color: PvColors.accent,
                      step: 2,
                      padding: const EdgeInsets.symmetric(horizontal: PvSpace.s, vertical: 2),
                      child: Text('ÚLTIMA', style: PvType.caption.copyWith(color: PvColors.bg)),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: PvSpace.xs),
              Text(facts, style: PvType.caption),
            ],
          ),
          SizedBox(
            width: 200,
            child: PvButton(
              key: PvKeys.siteRelease(release.tag),
              label: apk == null ? 'Ver la versión' : 'Descargar APK',
              tone: latest ? PvButtonTone.primary : PvButtonTone.secondary,
              onPressed: () => open(apk?.url ?? release.page),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.open});

  final OpenLink open;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('footer'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(height: 2, color: PvColors.surface2),
      const SizedBox(height: PvSpace.l),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: PvSpace.l,
        runSpacing: PvSpace.s,
        children: [
          Wrap(
            spacing: PvSpace.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const PrismMark(size: 20),
              Text('PixelVault · hecho con Flutter y Rust', style: PvType.caption),
            ],
          ),
          Wrap(
            spacing: PvSpace.l,
            children: [
              _Link(key: PvKeys.siteSection('footer-license'), label: 'Licencia GPL 3.0', onTap: () => open(SiteLinks.license), style: PvType.caption),
              _Link(key: PvKeys.siteSection('footer-code'), label: 'GitHub', onTap: () => open(SiteLinks.repo), style: PvType.caption),
            ],
          ),
        ],
      ),
    ],
  );
}
