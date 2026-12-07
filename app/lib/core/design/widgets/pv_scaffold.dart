import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Screen frame: dark background with the 10 px dot grid and safe padding.
class PvScaffold extends StatelessWidget {
  const PvScaffold({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 0)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PvColors.bg,
      body: CustomPaint(
        painter: const _DotGrid(),
        child: SafeArea(
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = PvColors.grid;
    for (var y = 0.0; y < size.height; y += 10) {
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawRect(Rect.fromLTWH(x, y, 1, 1), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGrid oldDelegate) => false;
}
