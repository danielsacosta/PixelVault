/// How far opening a "Tiempo" secret got: [done] of [total] squarings, at
/// [perSecond] squarings per second on this phone.
class TimeProgress {
  const TimeProgress({required this.done, required this.total, required this.perSecond});

  final int done;
  final int total;
  final int perSecond;

  TimeProgress copyWith({int? done}) => TimeProgress(done: done ?? this.done, total: total, perSecond: perSecond);

  /// 0..1.
  double get fraction => total <= 0 ? 1 : (done / total).clamp(0, 1).toDouble();

  /// Whole percent, never 100 until it is done.
  int get percent => done >= total ? 100 : (fraction * 100).floor().clamp(0, 99);

  /// Seconds of work left at this phone's speed.
  int get secondsLeft => perSecond <= 0 ? 0 : ((total - done).clamp(0, total) / perSecond).ceil();

  /// "Falta …" in the largest unit that reads well.
  String get remaining => 'Falta ${waitWords(secondsLeft)}';
}

/// A short Spanish wait: "menos de un minuto", "3 minutos", "2 horas", "1 día".
String waitWords(int seconds) {
  if (seconds < 60) return 'menos de un minuto';
  final minutes = (seconds / 60).ceil();
  if (minutes < 60) return _count(minutes, 'minuto', 'minutos');
  final hours = (seconds / 3600).ceil();
  if (hours < 48) return _count(hours, 'hora', 'horas');
  return _count((seconds / 86400).ceil(), 'día', 'días');
}

String _count(int n, String one, String many) => n == 1 ? '1 $one' : '$n $many';
