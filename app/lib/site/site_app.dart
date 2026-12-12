import 'package:material_ui/material_ui.dart';

import '../core/design/theme.dart';
import 'landing_page.dart';
import 'releases.dart';

/// The releases baked in when the site was built (`site.yml`).
const releasesJson = String.fromEnvironment('PV_RELEASES');

/// The landing as an app: one page, the app's theme.
Widget buildSite({required List<SiteRelease> releases, required OpenLink open}) => MaterialApp(
  title: 'PixelVault · Esconde mensajes en fotos, audios y videos',
  debugShowCheckedModeBanner: false,
  theme: buildPvTheme(),
  home: LandingPage(releases: releases, open: open),
);
