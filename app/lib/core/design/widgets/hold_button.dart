import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/motion.dart';
import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';

/// "Mantener para actuar": the button fills while held, pauses on release and
/// calls [onComplete] once at 100 %. Progress is reported every frame.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.seconds, required this.labelFor, this.onProgress, this.onComplete, this.enabled = true});

  final double seconds;
  final String Function(double progress, bool holding) labelFor;
  final ValueChanged<double>? onProgress;
  final VoidCallback? onComplete;
  final bool enabled;

  @override
  State<HoldButton> createState() => HoldButtonState();
}

class HoldButtonState extends State<HoldButton> with SingleTickerProviderStateMixin {
  late final HoldDriver _driver = HoldDriver(seconds: widget.seconds);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  bool _holding = false;
  bool _completed = false;

  double get progress => _driver.progress;

  void reset() => setState(() {
    _driver.reset();
    _completed = false;
  });

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final before = _driver.progress;
    final p = _driver.tick(dt, holding: _holding);
    if (p != before) {
      widget.onProgress?.call(p);
      setState(() {});
    }
    if (_driver.done && !_completed) {
      _completed = true;
      widget.onComplete?.call();
    }
    if (!_holding && _driver.velocity == 0) {
      _ticker.stop();
      _last = Duration.zero;
    }
  }

  void _set(bool holding) {
    if (!mounted || !widget.enabled || _completed) return;
    _holding = holding;
    if (holding && !_ticker.isActive) _ticker.start();
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _driver.progress;
    final label = widget.labelFor(p, _holding);
    return Semantics(
      identifier: semanticsId(widget.key),
      button: true,
      label: label,
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: PixelBox(
          height: 72,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: p,
                child: const ColoredBox(color: PvColors.accent),
              ),
              Center(
                child: Text(label, style: PvType.body.copyWith(fontSize: 18, color: p > 0.55 ? PvColors.bg : PvColors.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
