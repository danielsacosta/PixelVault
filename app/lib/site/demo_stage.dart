import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../core/design/widgets/pixel_box.dart';
import '../core/design/widgets/spectrogram.dart';
import '../core/motion/bit_stream.dart';
import '../core/motion/carrier_view.dart';
import '../core/motion/motion.dart';
import '../core/motion/scene.dart';
import 'demo_media.dart';

/// One turn of the demo loop: write the message in, rest, read it back, rest.
class DemoBeat {
  const DemoBeat(this.sealing, this.p, this.done);

  final bool sealing;
  final double p;
  final bool done;

  /// Where the loop is at [v] (0–1 of a turn).
  factory DemoBeat.at(double v) {
    if (v < 0.5) return DemoBeat(true, segment(v, 0, 0.42), v >= 0.42);
    return DemoBeat(false, segment(v, 0.5, 0.92), v >= 0.92);
  }

  String caption(int bits) {
    final clock = sealing ? BitTimeline.sealClock(bits) : BitTimeline.readClock(bits);
    final n = clock.head(p).floor();
    if (sealing) return done || n >= bits ? 'Los $bits bits están dentro.' : 'Escribiendo el bit ${n + 1} de $bits.';
    return done || n >= bits ? 'Los $bits bits salieron: el mensaje está de vuelta.' : 'Leyendo el bit ${n + 1} de $bits.';
  }
}

/// The app's real seal and reveal animation, playing on its own in a loop:
/// the message turns into bits that fly into the carrier, then come back out.
class DemoStage extends StatefulWidget {
  const DemoStage({super.key, required this.kind, this.height = 220});

  final CarrierKind kind;
  final double height;

  @override
  State<DemoStage> createState() => _DemoStageState();
}

class _DemoStageState extends State<DemoStage> with SingleTickerProviderStateMixin {
  final _link = BitLink();
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 16));

  @override
  void initState() {
    super.initState();
    // With fast motion (E2E) frames must settle: the demo stands still, mid-write.
    if (PvMotion.ambient) {
      _loop.repeat();
    } else {
      _loop.value = 0.22;
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  (CarrierScene, Uint8List?) get _media => switch (widget.kind) {
    CarrierKind.photo => (DemoMedia.photoScene(), DemoMedia.photo),
    CarrierKind.audio => (DemoMedia.soundScene(), null),
    CarrierKind.video => (DemoMedia.filmScene(), DemoMedia.frames.first),
  };

  Widget _fill(bool bounded, Widget child) => bounded ? Expanded(child: child) : SizedBox(height: widget.height, child: child);

  @override
  Widget build(BuildContext context) {
    final (scene, photo) = _media;
    final bits = scene.written!;
    final clip = scene.clip;
    return AnimatedBuilder(
      animation: _loop,
      builder: (context, _) {
        final beat = DemoBeat.at(_loop.value);
        final direction = beat.sealing ? BitDirection.seal : BitDirection.reveal;
        return LayoutBuilder(
          builder: (context, box) => BitStage(
            link: _link,
            bits: bits,
            mode: direction,
            p: beat.p,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelBox(
                  color: PvColors.surface1,
                  padding: const EdgeInsets.all(PvSpace.m),
                  child: BitTape(
                    bits: bits,
                    mode: direction,
                    p: beat.p,
                    link: _link,
                    minHeight: 44,
                    child: Text(DemoMedia.message, style: PvType.body),
                  ),
                ),
                const SizedBox(height: PvSpace.m),
                // In a box of fixed height the picture takes what is left.
                _fill(
                  box.hasBoundedHeight,
                  ClipRect(
                    child: CarrierView(
                      photo: photo,
                      kind: widget.kind,
                      backdrop: clip == null ? null : Spectrogram(levels: clip.spectrum, columns: clip.columns, rows: clip.rows),
                      spectrum: clip == null ? null : SpectrumLevels(clip.spectrum, clip.columns, clip.rows),
                      mode: beat.sealing ? CarrierMode.seal : CarrierMode.reveal,
                      progress: beat.done ? 1 : beat.p,
                      done: beat.done,
                      scene: scene,
                      link: _link,
                    ),
                  ),
                ),
                const SizedBox(height: PvSpace.s),
                Text(beat.caption(bits.length), style: PvType.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );
      },
    );
  }
}
