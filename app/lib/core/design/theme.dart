import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Builds the single dark pixel theme of the app.
ThemeData buildPvTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: PvColors.bg,
    fontFamily: PvType.family,
    colorScheme: const ColorScheme.dark(primary: PvColors.accent, onPrimary: PvColors.bg, surface: PvColors.surface1, onSurface: PvColors.ink),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: PvColors.accent),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
}
