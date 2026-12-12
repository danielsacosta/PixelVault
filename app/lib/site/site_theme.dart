import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';

/// [vw] percent of [width], kept between [min] and [max] (CSS `clamp`).
double fluid(double width, double min, double vw, double max) => (width * vw / 100).clamp(min, max);

/// The landing's display sizes: the app's Pixelify Sans, set big and tight
/// like the portfolio and bloqui.github.io. They grow with the window.
abstract final class SiteType {
  static TextStyle hero(double w) => PvType.hero.copyWith(fontSize: fluid(w, 44, 6.2, 88), height: 0.98, letterSpacing: -1);
  static TextStyle h2(double w) => PvType.display.copyWith(fontSize: fluid(w, 34, 5.2, 64), height: 1.02, letterSpacing: -0.5);
  static TextStyle statement(double w) => PvType.display.copyWith(fontSize: fluid(w, 28, 5, 68), height: 1.08, fontWeight: FontWeight.w400);
  static TextStyle cardTitle(double w) => PvType.display.copyWith(fontSize: fluid(w, 28, 3.4, 46), height: 1.02);
  static TextStyle lead(double w) => PvType.body.copyWith(fontSize: fluid(w, 17, 1.6, 20), height: 1.45, color: PvColors.inkMuted);
  static final eyebrow = PvType.label.copyWith(color: PvColors.accent, letterSpacing: 2);
}

/// The landing's spacing: between sections, and the side gutter.
abstract final class SiteSpace {
  static double section(double w) => fluid(w, 88, 12, 152);
  static double gutter(double w) => fluid(w, PvSpace.l, 4, 40);
  static const header = 72.0;
  static const maxWidth = 1200.0;
}
