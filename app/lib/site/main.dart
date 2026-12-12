import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'releases.dart';
import 'site_app.dart';

/// Entry of the landing page (Flutter web, published on GitHub Pages):
/// `flutter build web -t lib/site/main.dart`.
void main() {
  runApp(buildSite(releases: SiteRelease.parseAll(releasesJson), open: (url) => web.window.open(url.toString(), '_blank', 'noopener')));
}
