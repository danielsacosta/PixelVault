import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../core/design/widgets/pixel_box.dart';
import '../core/design/widgets/prism_mark.dart';
import '../core/design/widgets/pv_button.dart';
import '../core/design/widgets/pv_scaffold.dart';
import '../core/motion/carrier_view.dart';
import '../core/testing/keys.dart';
import 'demo_stage.dart';
import 'releases.dart';
import 'scroll_fx.dart';
import 'site_theme.dart';

/// Opens a link in a new tab (the web entry passes the real one).
typedef OpenLink = void Function(Uri url);

abstract final class SiteLinks {
  static final repo = Uri.parse('https://github.com/danielsacosta/PixelVault');
  static final releases = Uri.parse('https://github.com/danielsacosta/PixelVault/releases');
  static final license = Uri.parse('https://github.com/danielsacosta/PixelVault/blob/main/LICENSE');
}

/// Wide screens get two columns.
const double siteWide = 920;

/// What the app needs (Flutter's minSdk 24).
const siteRequires = 'Android 7 o más';

/// The project's landing page, in the style of bloqui.github.io and the
/// portfolio (big type, lots of room, motion tied to the scroll) with the
/// app's own pixel look: its palette, its font, its prism and its real seal
/// animation for each carrier.
class LandingPage extends StatefulWidget {
  const LandingPage({super.key, required this.releases, required this.open});

  final List<SiteRelease> releases;
  final OpenLink open;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final _scroll = ScrollController();
  final _sections = {
    for (final id in ['steps', 'carriers', 'trust', 'faq', 'downloads', ...CarrierKind.values.map((k) => k.name)]) id: GlobalKey(),
  };
  var _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final s = _scroll.offset > 8;
      if (s != _scrolled) setState(() => _scrolled = s);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(String id) {
    final at = _sections[id]?.currentContext;
    if (at == null) return;
    // Lands just below the bar, which floats over the page.
    final box = at.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset.zero).dy;
    final p = _scroll.position;
    final to = (p.pixels + top - SiteSpace.header - PvSpace.l).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= siteWide;
    final gutter = SiteSpace.gutter(w), gap = SizedBox(height: SiteSpace.section(w));
    final releases = widget.releases, open = widget.open;
    final latest = releases.where((r) => r.apk != null).firstOrNull;
    Widget wrap(Widget child) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: SiteSpace.maxWidth + 2 * gutter),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: child,
        ),
      ),
    );
    return PvScaffold(
      padding: EdgeInsets.zero,
      child: SiteScroll(
        controller: _scroll,
        top: SiteSpace.header,
        child: Stack(
          children: [
            // A web page, not an app screen: like PvPage the whole page
            // scrolls as one, but only the bar stays, as on any website.
            SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.only(top: SiteSpace.header),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  wrap(_Hero(wide: wide, latest: latest, open: open, onMore: () => _go('carriers'))),
                  gap,
                  wrap(
                    ScrubText(
                      'Una foto cualquiera, con un mensaje que nadie ve. Sin servidor y sin cuentas: solo lo abre quien tiene el candado.',
                      style: SiteType.statement(w).copyWith(color: PvColors.ink),
                    ),
                  ),
                  gap,
                  wrap(_Steps(key: _sections['steps'], wide: wide)),
                  gap,
                  wrap(_Carriers(key: _sections['carriers'], wide: wide, keys: _sections, go: _go)),
                  gap,
                  wrap(_Trust(key: _sections['trust'], wide: wide)),
                  gap,
                  wrap(_Faq(key: _sections['faq'], wide: wide)),
                  gap,
                  wrap(_Downloads(key: _sections['downloads'], wide: wide, releases: releases, open: open)),
                  SizedBox(height: SiteSpace.section(w) * 0.6),
                  wrap(_Footer(open: open)),
                  const SizedBox(height: PvSpace.xl),
                ],
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _Header(scrolled: _scrolled, wrap: wrap, open: open, go: _go),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text that opens a link or jumps, violet, with a hand cursor.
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

/// The app's pixel button, with the web's hand cursor.
class _Button extends StatelessWidget {
  const _Button({required this.buttonKey, required this.label, required this.onPressed, this.tone = PvButtonTone.primary, this.width});

  final Key buttonKey;
  final String label;
  final VoidCallback onPressed;
  final PvButtonTone tone;
  final double? width;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: SizedBox(
      width: width,
      child: PvButton(key: buttonKey, label: label, tone: tone, onPressed: onPressed),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.scrolled, required this.wrap, required this.open, required this.go});

  final bool scrolled;
  final Widget Function(Widget) wrap;
  final OpenLink open;
  final void Function(String id) go;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final links = [('steps', 'Cómo funciona'), ('carriers', 'Portadores'), ('trust', 'Privacidad'), ('faq', 'Preguntas')];
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: SiteSpace.header,
          decoration: BoxDecoration(
            color: PvColors.bg.withValues(alpha: 0.82),
            border: Border(bottom: BorderSide(color: scrolled ? PvColors.surface2 : PvColors.bg.withValues(alpha: 0), width: 2)),
          ),
          child: wrap(
            Row(
              key: PvKeys.siteNav,
              children: [
                const PrismMark(size: 26),
                const SizedBox(width: PvSpace.m),
                Flexible(
                  child: Text('PIXELVAULT', style: PvType.heading, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                ),
                const SizedBox(width: PvSpace.l),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    // Never wider than the bar: with real fonts it fits as is.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          if (w >= 1100)
                            for (final (id, label) in links) ...[
                              _Link(
                                key: PvKeys.siteSection('nav-$id'),
                                label: label,
                                onTap: () => go(id),
                                style: PvType.label.copyWith(color: PvColors.inkMuted),
                              ),
                              const SizedBox(width: PvSpace.l),
                            ],
                        ],
                      ),
                    ),
                  ),
                ),
                _Link(key: PvKeys.siteSection('nav-code'), label: 'Código', onTap: () => open(SiteLinks.repo)),
                if (w >= 480) ...[
                  const SizedBox(width: PvSpace.l),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      key: PvKeys.siteSection('nav-download'),
                      onTap: () => go('downloads'),
                      child: PixelBox(
                        color: PvColors.ink,
                        padding: const EdgeInsets.symmetric(horizontal: PvSpace.l, vertical: PvSpace.s + 2),
                        child: Text('Descargar', style: PvType.label.copyWith(color: PvColors.bg)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.wide, required this.latest, required this.open, required this.onMore});

  final bool wide;
  final SiteRelease? latest;
  final OpenLink open;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final apk = latest?.apk;
    final full = w < 600;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Reveal(child: Text('Tu secreto viaja dentro de una foto.', style: SiteType.hero(w))),
        const SizedBox(height: PvSpace.xl),
        Reveal(
          delay: const Duration(milliseconds: 250),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'PixelVault esconde mensajes dentro de fotos, audios y videos. Sin servidor y sin cuentas: '
              'el mensaje va en el archivo, y solo lo abre quien tiene el candado.',
              style: SiteType.lead(w),
            ),
          ),
        ),
        const SizedBox(height: PvSpace.xl),
        Reveal(
          delay: const Duration(milliseconds: 350),
          child: Wrap(
            spacing: PvSpace.m,
            runSpacing: PvSpace.m,
            children: [
              _Button(
                buttonKey: PvKeys.siteDownload,
                width: full ? double.infinity : 280,
                label: apk == null ? 'Ver versiones' : 'Descargar para Android',
                onPressed: () => open(apk?.url ?? SiteLinks.releases),
              ),
              _Button(
                buttonKey: PvKeys.siteSource,
                width: full ? double.infinity : 200,
                label: 'Ver el código',
                tone: PvButtonTone.secondary,
                onPressed: () => open(SiteLinks.repo),
              ),
            ],
          ),
        ),
        const SizedBox(height: PvSpace.m),
        Reveal(
          delay: const Duration(milliseconds: 450),
          child: Text(
            apk == null ? 'Android · código abierto (GPL 3.0)' : 'APK · ${apk.size} · versión ${latest!.version} · ${shortDate(latest!.published)}',
            style: PvType.caption,
          ),
        ),
      ],
    );
    final visual = SizedBox(
      height: wide ? 540 : 440,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ScrollFx(
              span: ScrollSpan.exit,
              builder: (context, p, _) => PixelRings(radii: wide ? const [100, 150, 200, 250] : const [80, 125, 170, 210], scale: 1 + p * 0.45),
            ),
          ),
          Reveal(
            delay: const Duration(milliseconds: 150),
            rise: 40,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: const PixelBox(
                color: PvColors.bg,
                step: 6,
                padding: EdgeInsets.all(PvSpace.m),
                child: WhenVisible(child: DemoStage(kind: CarrierKind.photo, height: 250)),
              ),
            ),
          ),
        ],
      ),
    );
    final body = wide
        ? Row(
            children: [
              Expanded(flex: 23, child: copy),
              const SizedBox(width: PvSpace.xxl),
              Expanded(flex: 17, child: visual),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              copy,
              const SizedBox(height: PvSpace.xl),
              visual,
            ],
          );
    // As you leave it, the hero drifts up and fades (data-scroll="exit").
    return ScrollFx(
      span: ScrollSpan.exit,
      builder: (context, p, child) => Opacity(
        opacity: (1 - p * 1.1).clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, -80 * p), child: child),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: wide ? PvSpace.xxl : PvSpace.xl),
        child: body,
      ),
    );
  }
}

/// Eyebrow and big title of a section.
class _Head extends StatelessWidget {
  const _Head(this.eyebrow, this.title, {this.lead});

  final String eyebrow;
  final String title;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: EdgeInsets.only(bottom: fluid(w, 40, 6, 72)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Reveal(child: Text(eyebrow.toUpperCase(), style: SiteType.eyebrow)),
          const SizedBox(height: PvSpace.m),
          Reveal(
            delay: const Duration(milliseconds: 80),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Text(title, style: SiteType.h2(w)),
            ),
          ),
          if (lead != null) ...[
            const SizedBox(height: PvSpace.l),
            Reveal(
              delay: const Duration(milliseconds: 160),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(lead!, style: SiteType.lead(w)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Items in [columns], each under a thin rule, rising in one after another.
class _Ruled extends StatelessWidget {
  const _Ruled({required this.columns, required this.items});

  final int columns;
  final List<(String, String, String?)> items;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    Widget item(int i) {
      final (title, body, mark) = items[i];
      return Reveal(
        delay: Duration(milliseconds: 80 * (i % columns)),
        child: Container(
          padding: const EdgeInsets.only(top: PvSpace.l, bottom: PvSpace.l),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: PvColors.surface3, width: 2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mark != null) ...[Text(mark, style: PvType.label.copyWith(color: PvColors.accent)), const SizedBox(height: PvSpace.m)],
              Text(title, style: PvType.title.copyWith(fontSize: fluid(w, 22, 2.2, 28))),
              const SizedBox(height: PvSpace.s),
              Text(body, style: PvType.body.copyWith(color: PvColors.inkMuted, fontSize: 16)),
            ],
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += columns) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: PvSpace.xl),
                Expanded(child: i + j < items.length ? item(i + j) : const SizedBox()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _Steps extends StatelessWidget {
  const _Steps({super.key, required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('steps'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Head('Cómo funciona', 'Tres pasos, todo en tu teléfono.'),
      _Ruled(
        columns: wide ? 3 : 1,
        items: const [
          ('Escribe', 'Escribe tu mensaje y elige la foto, el audio o el video que lo va a llevar.', '01'),
          ('Elige el candado', 'Con clave, solo para una persona que conectaste por QR, o Tiempo: se abre tras un cálculo que no se puede apurar.', '02'),
          ('Compártelo', 'El archivo se ve y suena igual. Envíalo por donde quieras: el mensaje va adentro.', '03'),
        ],
      ),
    ],
  );
}

/// One carrier, on its own coloured card.
class _CarrierCard {
  const _CarrierCard(this.kind, this.number, this.name, this.title, this.body, this.color, this.text);

  final CarrierKind kind;
  final String number;
  final String name;
  final String title;
  final String body;
  final Color color;
  final Color text;
}

const _cards = [
  _CarrierCard(
    CarrierKind.photo,
    '01',
    'Foto',
    'Un bit en cada bloque de 8 × 8 píxeles.',
    'En las frecuencias que la compresión JPEG respeta, fila por fila. Llega entera por WhatsApp y Telegram enviada como foto.',
    PvColors.accent,
    PvColors.bg,
  ),
  _CarrierCard(
    CarrierKind.audio,
    '02',
    'Audio',
    'En la energía de tu voz.',
    'Cada bit sube o baja la energía de tres bandas de la voz, entre 300 y 2 800 Hz. Resiste las notas de voz de WhatsApp y Telegram.',
    PvColors.surface2,
    PvColors.ink,
  ),
  _CarrierCard(
    CarrierKind.video,
    '03',
    'Video',
    'En los cuadros clave del comienzo.',
    'Bloque por bloque, en los primeros cuadros; el resto del video queda igual. Hoy llega entero enviado como archivo.',
    PvColors.sand,
    PvColors.bg,
  ),
];

class _Carriers extends StatelessWidget {
  const _Carriers({super.key, required this.wide, required this.keys, required this.go});

  final bool wide;
  final Map<String, GlobalKey> keys;
  final void Function(String id) go;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final cardHeight = wide ? 560.0 : (size.height - 104).clamp(560.0, 680.0);
    return Column(
      key: PvKeys.siteSection('carriers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Head('Tres portadores', 'La misma animación que ves en la app.', lead: 'Cada bit cae donde el motor lo escribe, en el orden en que lo escribe.'),
        Reveal(
          child: Wrap(
            spacing: PvSpace.s,
            runSpacing: PvSpace.s,
            children: [
              for (final c in _cards)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Semantics(
                    button: true,
                    identifier: semanticsId(PvKeys.siteCarrier(c.kind.name)),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      key: PvKeys.siteCarrier(c.kind.name),
                      onTap: () => go(c.kind.name),
                      child: PixelBox(
                        color: PvColors.surface2,
                        padding: const EdgeInsets.symmetric(horizontal: PvSpace.l, vertical: PvSpace.m),
                        child: Text('${c.number}  ${c.name}', style: PvType.label),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: PvSpace.xl),
        CardStack(
          card: cardHeight,
          children: [
            for (final c in _cards)
              KeyedSubtree(
                key: keys[c.kind.name],
                child: _CardView(card: c, wide: wide, width: w),
              ),
          ],
        ),
      ],
    );
  }
}

class _CardView extends StatelessWidget {
  const _CardView({required this.card, required this.wide, required this.width});

  final _CarrierCard card;
  final bool wide;
  final double width;

  @override
  Widget build(BuildContext context) {
    final pad = fluid(width, 22, 4, 56);
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${card.number}   ${card.name}'.toUpperCase(), style: PvType.label.copyWith(color: card.text.withValues(alpha: 0.7), letterSpacing: 2)),
        if (wide) const Spacer() else const SizedBox(height: PvSpace.m),
        Text(card.title, style: SiteType.cardTitle(width).copyWith(color: card.text)),
        const SizedBox(height: PvSpace.m),
        Text(card.body, style: PvType.body.copyWith(color: card.text.withValues(alpha: 0.78), fontSize: 16)),
      ],
    );
    final art = PixelBox(
      color: PvColors.bg,
      step: 6,
      padding: const EdgeInsets.all(PvSpace.m),
      child: LayoutBuilder(
        builder: (context, c) => WhenVisible(
          // The tape, the gap and the caption take about 120 px.
          child: DemoStage(kind: card.kind, height: (c.maxHeight - 120).clamp(120.0, 300.0)),
        ),
      ),
    );
    return PixelBox(
      color: card.color,
      step: 8,
      padding: EdgeInsets.all(pad),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: copy),
                SizedBox(width: pad),
                Expanded(
                  child: Center(child: SizedBox(height: 440, child: art)),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                copy,
                SizedBox(height: pad),
                Expanded(child: art),
              ],
            ),
    );
  }
}

class _Trust extends StatelessWidget {
  const _Trust({super.key, required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) => Column(
    key: PvKeys.siteSection('trust'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Head('Por qué confiar', 'Nada que tengas que creernos.'),
      _Ruled(
        columns: wide ? 3 : 1,
        items: const [
          ('Sin servidor', 'No hay a dónde subir nada: el mensaje solo existe dentro del archivo que envías.', null),
          ('Sin cuentas', 'No te registras. Tu identidad es una llave que se crea y se queda en tu teléfono.', null),
          ('Cifrado probado', 'AES-256-GCM, Argon2id y X25519. Reed-Solomon repara lo que la compresión rompe.', null),
          ('Motor en Rust', 'El cifrado y el procesamiento de la señal corren en un motor en Rust con más del 90 % de cobertura.', null),
          ('Medido, no supuesto', 'Antes de enviar, la app pasa el archivo por la compresión de cada red y te dice si llega.', null),
          ('Código abierto', 'Licencia GPL 3.0: puedes leer, compilar y auditar cada línea.', null),
        ],
      ),
    ],
  );
}

const faqs = [
  (
    '¿Se nota que el archivo lleva algo?',
    'No a simple vista ni al oído. Los cambios son pequeños y van donde la compresión no mira; el archivo pesa casi lo mismo.',
  ),
  (
    '¿Qué pasa si lo envío por WhatsApp o Telegram?',
    'Fotos y notas de voz llegan bien. Antes de enviar, la app pasa el archivo por la compresión de cada red y te dice si el mensaje sobrevive. El video, por ahora, envíalo como archivo.',
  ),
  ('¿Necesito internet o una cuenta?', 'No. Todo pasa en tu teléfono, sin servidor y sin registro. Ni siquiera esta página le pide nada a nadie al abrirla.'),
  (
    '¿Qué candado elijo?',
    'Clave, si se la puedes decir a la otra persona en persona. Solo para, si la conectaste por QR: nadie más puede abrirlo. Tiempo, si debe abrirse más adelante.',
  ),
  ('¿Y en iPhone?', 'El código compila para iOS, pero todavía no hay versión publicada. Por ahora, Android 7 o más.'),
];

class _Faq extends StatefulWidget {
  const _Faq({super.key, required this.wide});

  final bool wide;

  @override
  State<_Faq> createState() => _FaqState();
}

class _FaqState extends State<_Faq> {
  final _open = <int>{};

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final list = Reveal(
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: PvColors.surface3, width: 2)),
        ),
        child: Column(
          children: [
            for (final (i, (q, a)) in faqs.indexed)
              Container(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: PvColors.surface3, width: 2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Semantics(
                        button: true,
                        expanded: _open.contains(i),
                        identifier: semanticsId(PvKeys.siteFaq(i)),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          key: PvKeys.siteFaq(i),
                          onTap: () => setState(() => _open.contains(i) ? _open.remove(i) : _open.add(i)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: PvSpace.l),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(q, style: PvType.heading.copyWith(fontSize: fluid(w, 18, 1.8, 21))),
                                ),
                                const SizedBox(width: PvSpace.l),
                                AnimatedRotation(
                                  turns: _open.contains(i) ? 0.125 : 0,
                                  duration: const Duration(milliseconds: 250),
                                  child: Text('+', style: PvType.title.copyWith(color: PvColors.inkMuted)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      curve: siteEase,
                      alignment: Alignment.topCenter,
                      child: _open.contains(i)
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: PvSpace.l, right: PvSpace.xxl),
                              child: Text(a, style: PvType.body.copyWith(color: PvColors.inkMuted, fontSize: 16)),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    const head = _Head('Preguntas', 'Lo que te preguntas antes de instalarla.');
    return Container(
      key: PvKeys.siteSection('faq'),
      child: widget.wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(flex: 4, child: head),
                const SizedBox(width: PvSpace.xxl),
                Expanded(flex: 6, child: list),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, list]),
    );
  }
}

class _Downloads extends StatelessWidget {
  const _Downloads({super.key, required this.wide, required this.releases, required this.open});

  final bool wide;
  final List<SiteRelease> releases;
  final OpenLink open;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final latest = releases.firstOrNull;
    final apk = latest?.apk;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('DESCARGAR', style: SiteType.eyebrow.copyWith(color: PvColors.bg.withValues(alpha: 0.7))),
        const SizedBox(height: PvSpace.m),
        Text('Llévalo en tu bolsillo.', style: SiteType.h2(w).copyWith(color: PvColors.bg)),
        const SizedBox(height: PvSpace.xl),
        if (latest == null)
          Text('Las versiones se publican en GitHub.', style: PvType.body.copyWith(color: PvColors.bg))
        else ...[
          Wrap(
            spacing: PvSpace.s,
            runSpacing: PvSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(latest.name, style: PvType.heading.copyWith(color: PvColors.bg)),
              PixelBox(
                color: PvColors.bg,
                step: 2,
                padding: const EdgeInsets.symmetric(horizontal: PvSpace.s, vertical: 2),
                child: Text('ÚLTIMA', style: PvType.caption.copyWith(color: PvColors.accentLight)),
              ),
            ],
          ),
          const SizedBox(height: PvSpace.xs),
          Text(_facts(latest), style: PvType.caption.copyWith(color: PvColors.bg.withValues(alpha: 0.75))),
          const SizedBox(height: PvSpace.l),
          _Button(
            buttonKey: PvKeys.siteRelease(latest.tag),
            width: w < 600 ? double.infinity : 240,
            label: apk == null ? 'Ver la versión' : 'Descargar APK',
            tone: PvButtonTone.secondary,
            onPressed: () => open(apk?.url ?? latest.page),
          ),
          const SizedBox(height: PvSpace.m),
          Text(
            '$siteRequires. Android te pide permitir instalar apps de origen desconocido la primera vez.',
            style: PvType.caption.copyWith(color: PvColors.bg.withValues(alpha: 0.75)),
          ),
        ],
        const SizedBox(height: PvSpace.s),
        _Link(
          key: PvKeys.siteReleases,
          label: 'Todas las versiones en GitHub',
          onTap: () => open(SiteLinks.releases),
          style: PvType.label.copyWith(color: PvColors.bg, decoration: TextDecoration.underline, decorationColor: PvColors.bg),
        ),
      ],
    );
    final art = SizedBox(
      height: wide ? 380 : 260,
      child: ScrollFx(
        initial: 0.5,
        builder: (context, p, _) => Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: PixelRings(radii: wide ? const [120, 175, 230] : const [80, 115, 150], color: PvColors.bg, scale: 0.8 + p * 0.4),
            ),
            Transform.translate(
              offset: Offset(0, (0.5 - p) * 120),
              child: PrismMark(size: wide ? 168 : 120),
            ),
          ],
        ),
      ),
    );
    final panel = PixelBox(
      color: PvColors.accent,
      step: 8,
      padding: EdgeInsets.all(fluid(w, 28, 5, 72)),
      child: wide
          ? Row(
              children: [
                Expanded(flex: 11, child: copy),
                const SizedBox(width: PvSpace.l),
                Expanded(flex: 9, child: art),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                art,
                const SizedBox(height: PvSpace.l),
                copy,
              ],
            ),
    );
    final older = releases.skip(1).toList();
    return Column(
      key: PvKeys.siteSection('downloads'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Reveal(child: panel),
        if (older.isNotEmpty) ...[
          SizedBox(height: fluid(w, 40, 5, 64)),
          Reveal(child: Text('VERSIONES ANTERIORES', style: SiteType.eyebrow)),
          const SizedBox(height: PvSpace.m),
          for (final r in older)
            Reveal(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: PvSpace.m),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: PvColors.surface3, width: 2)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: PvSpace.l,
                  runSpacing: PvSpace.xs,
                  children: [
                    Wrap(
                      spacing: PvSpace.l,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(r.name, style: PvType.heading),
                        Text(_facts(r), style: PvType.caption),
                      ],
                    ),
                    _Link(key: PvKeys.siteRelease(r.tag), label: r.apk == null ? 'Ver la versión' : 'Descargar APK', onTap: () => open(r.apk?.url ?? r.page)),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  static String _facts(SiteRelease r) =>
      [shortDate(r.published), if (r.shortCommit.isNotEmpty) 'commit ${r.shortCommit}', if (r.apk != null) r.apk!.size].join(' · ');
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
