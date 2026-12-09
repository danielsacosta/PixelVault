import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/core/design/tokens.dart';

String _hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

void main() {
  const res = 'android/app/src/main/res';

  test('the Android launcher icon is the brand prism on the app background', () {
    final fg = File('$res/drawable/ic_launcher_foreground.xml').readAsStringSync();
    final paths = RegExp(r'fillColor="(#\w+)" android:pathData="M([\d.]+),([\d.]+)h([\d.]+)v([\d.]+)')
        .allMatches(fg)
        .map((m) => [m[1], for (var i = 2; i <= 5; i++) double.parse(m[i]!)])
        .toList();
    // Same geometry as PrismPainter: 5 white rows in a staircase and 4 violet steps.
    final ink = _hex(PvColors.ink.toARGB32()), accent = _hex(PvColors.accent.toARGB32());
    const u = 9.0, o = 31.5;
    final expected = [
      for (var r = 0; r < 5; r++) ...[
        [ink, o, o + r * u, (r + 1) * u, u],
        if (r < 4) [accent, o + (r + 1) * u, o + r * u, u, u],
      ],
    ];
    expect(paths, expected);

    final bg = File('$res/values/ic_launcher_background.xml').readAsStringSync();
    expect(bg, contains(_hex(PvColors.bg.toARGB32())));
    for (final name in ['ic_launcher', 'ic_launcher_round']) {
      expect(File('$res/mipmap-anydpi-v26/$name.xml').readAsStringSync(), contains('@drawable/ic_launcher_foreground'));
    }
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(), contains('@mipmap/ic_launcher_round'));
  });
}
