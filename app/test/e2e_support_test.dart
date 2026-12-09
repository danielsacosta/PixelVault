import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/video.dart';

void main() {
  test('the video the E2E embeds is the engine\'s fixture, byte for byte', () {
    expect(foreignVideo, File('../engine/crates/pv_video/tests/fixtures/high_bframes_rotated.mp4').readAsBytesSync());
  });
}
