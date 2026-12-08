import 'package:flutter_test/flutter_test.dart';
import 'package:pixelvault/data/carriers.dart';
import 'package:pixelvault/engine/engine_gateway.dart';
import 'package:pixelvault/engine/fake_engine.dart';

void main() {
  final e = FakeEngine();

  test('every format answers the same questions', () async {
    final photo = await e.encodePng(await e.sealImage(await e.prepareCover(FakeEngine.photo()), 'i', const OpenLock()));
    final audio = await e.sealAudio(FakeEngine.audio(), 'a', const OpenLock());
    final video = await e.sealVideo(FakeEngine.video(), 'v', const OpenLock());
    final files = {MediaFormat.image: photo, MediaFormat.audio: audio, MediaFormat.video: video};
    for (final MapEntry(key: format, value: file) in files.entries) {
      expect((await e.inspectFile(format, file)).lock, LockType.open, reason: '$format');
      expect((await e.revealFile(format, file, const Unlock())).message, format.name[0]);
      expect(await e.survivalOfFile(format, file), isNotEmpty);
    }
  });

  test('the picture: the photo, the video poster or the audio clip', () async {
    final photo = FakeEngine.photo();
    final image = await e.pictureOf(MediaFormat.image, photo);
    expect((image.photo, image.clip), (photo, null));
    final audio = await e.pictureOf(MediaFormat.audio, FakeEngine.audio());
    expect((audio.photo, audio.clip?.durationMs), (null, 20000));
    final video = await e.pictureOf(MediaFormat.video, FakeEngine.video());
    expect(e.mediaKind(video.photo!), MediaFormat.image);
    expect(video.clip, isNull);
  });
}
