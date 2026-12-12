import 'package:material_ui/material_ui.dart';

/// Colour tokens from `spec/05-design-system.md`. Never hard-code colours in widgets.
abstract final class PvColors {
  static const bg = Color(0xFF0E0D12);
  static const grid = Color(0xFF1B1924);
  static const surface1 = Color(0xFF17151E);
  static const surface2 = Color(0xFF1F1C29);
  static const surface3 = Color(0xFF2C2838);
  static const ink = Color(0xFFEDEBF2);
  static const inkMuted = Color(0xFFA9A4B8);
  static const accent = Color(0xFFA493FF);
  static const accentLight = Color(0xFFC6BCFF);
  static const accentDim = Color(0xFF6A5FB0);
  static const sand = Color(0xFFC9C2B0);
  static const scrim = Color(0xB808070C);
}

/// Type scale: Pixelify Sans only, 14 px minimum, regular weight (only the
/// big counters use the semibold). Hierarchy comes from size and colour. Line heights land on whole
/// pixels (multiples of 4) so lines stack evenly and nothing looks stretched.
abstract final class PvType {
  static const family = 'PixelifySans';
  static const _base = TextStyle(fontFamily: family, color: PvColors.ink, height: 1.25, letterSpacing: 0.2);

  /// Only the landing's headline, on wide screens.
  static final hero = _base.copyWith(fontSize: 44, height: 48 / 44, fontWeight: FontWeight.w600);
  static final display = _base.copyWith(fontSize: 28, height: 32 / 28, fontWeight: FontWeight.w600);
  static final title = _base.copyWith(fontSize: 24, height: 28 / 24);
  static final heading = _base.copyWith(fontSize: 20, height: 24 / 20);
  static final body = _base.copyWith(fontSize: 17, height: 24 / 17);
  static final label = _base.copyWith(fontSize: 15, height: 20 / 15);
  static final caption = _base.copyWith(fontSize: 14, height: 20 / 14, color: PvColors.inkMuted);
}

/// Spacing scale in logical pixels.
abstract final class PvSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 20.0;
  static const xl = 28.0;
  static const xxl = 56.0;

  /// Between the landing's sections, on wide screens.
  static const section = 96.0;
  static const touch = 44.0;
}
