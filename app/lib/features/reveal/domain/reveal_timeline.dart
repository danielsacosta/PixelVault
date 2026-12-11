import '../../../core/motion/motion.dart';
import '../../../core/motion/scene.dart';
import '../../../engine/engine_gateway.dart';

/// Phase windows over the reveal progress. They overlap on purpose.
const revealPhases = [(0.0, 0.24), (0.20, 0.48), (0.46, 0.70), (0.68, 0.96)];

/// Progress the animation can reach before the engine has answered.
/// The reveal never shows letters that were not decrypted yet.
const revealWaitCap = 0.68;

const _labels = {
  MediaFormat.image: ['Escanear', 'Extraer', 'Reparar', 'Descifrar'],
  MediaFormat.audio: ['Escuchar', 'Separar', 'Reparar', 'Descifrar'],
  MediaFormat.video: ['Leer', 'Apilar', 'Reparar', 'Descifrar'],
};

const _captions = {
  MediaFormat.image: [
    'Cada bloque de 8×8 píxeles guarda un pedacito del mensaje.',
    'Los cambios son tan pequeños que el ojo no los ve. Aquí salen como bits.',
    'Si la foto se comprimió, algunos bits llegan dañados. Se reparan solos.',
    'Con tu clave, los bits vuelven a ser palabras.',
    'Listo. La foto sigue igual y el secreto ya es tuyo.',
  ],
  MediaFormat.audio: [
    'El secreto va dentro del sonido, donde el oído casi no llega.',
    'Al separar las frecuencias, el mensaje aparece dibujado.',
    'Los ruidos de la grabación se corrigen solos.',
    'El texto se descifra.',
    'Listo. El audio suena igual y el secreto ya es tuyo.',
  ],
  MediaFormat.video: [
    'Uno de cada tres cuadros lleva una parte del secreto.',
    'Cada capa sola es ruido. Juntas, el mensaje se enfoca.',
    'Se reparan los cuadros que la red comprimió.',
    'El texto se descifra.',
    'Listo. El clip se ve igual y el secreto ya es tuyo.',
  ],
};

/// Everything the reveal screen draws for a given progress. Pure and testable.
class RevealFrame {
  const RevealFrame({
    required this.step,
    required this.fills,
    required this.labels,
    required this.caption,
    required this.counter,
    required this.text,
    required this.cardOpacity,
  });

  /// Current phase 0–3, or 4 when finished.
  final int step;
  final List<double> fills;
  final List<String> labels;
  final String caption;
  final String counter;

  /// Message as currently decoded: letters, scrambling glyphs or hidden dots.
  final String text;
  final double cardOpacity;
}

const _junk = '01#%&\$?*<>/=+';

RevealFrame revealFrame({required double p, required MediaFormat format, RevealData? data, int tick = 0}) {
  var step = 0;
  for (var i = 0; i < revealPhases.length; i++) {
    if (p >= revealPhases[i].$1) step = i;
  }
  if (p >= 0.96) step = 4;
  final fills = [for (final (a, b) in revealPhases) segment(p, a, b)];
  // The same clocks the carrier and the tape run on, over the bits read.
  final bits = data?.written?.length ?? data?.bitsRead ?? 0;
  final fixed = data?.bytesCorrected ?? 0;
  final msg = data?.message ?? '';
  final letters = msg.replaceAll(' ', '').length;
  final buf = StringBuffer();
  var shown = 0;
  for (var i = 0; i < msg.length; i++) {
    final ch = msg[i];
    final start = 0.70 + i * (0.20 / (msg.isEmpty ? 1 : msg.length));
    final t = segment(p, start, start + 0.05);
    if (ch == ' ') {
      buf.write(' ');
    } else if (t >= 1) {
      buf.write(ch);
      shown++;
    } else if (t > 0) {
      buf.write(_junk[(tick + i * 3) % _junk.length]);
    } else {
      buf.write('·');
    }
  }
  final counter = switch (step) {
    0 => '${format == MediaFormat.audio ? 'Celda' : 'Bloque'} ${BitTimeline.readClock(bits).head(p).round()} de $bits',
    1 => 'Bits ${BitTimeline.liftClock(bits).head(p).round()} de $bits',
    2 => 'Bytes reparados ${(smooth(segment(p, 0.58, 0.66)) * fixed).round()} de $fixed',
    3 => 'Letras $shown de $letters',
    _ => 'Mensaje completo',
  };
  return RevealFrame(
    step: step,
    fills: fills,
    labels: _labels[format]!,
    caption: _captions[format]![step],
    counter: counter,
    text: buf.toString(),
    cardOpacity: smooth(segment(p, 0.9, 1)),
  );
}

List<String> revealCaptions(MediaFormat f) => _captions[f]!;
List<String> revealLabels(MediaFormat f) => _labels[f]!;
