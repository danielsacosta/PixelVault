import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Clips its child with stepped "pixel" corners (`.px` / `.ps` in the design).
class PixelClipper extends CustomClipper<Path> {
  const PixelClipper(this.step);

  final double step;

  @override
  Path getClip(Size size) {
    final s = step, w = size.width, h = size.height;
    return Path()
      ..moveTo(0, s)
      ..lineTo(s, s)
      ..lineTo(s, 0)
      ..lineTo(w - s, 0)
      ..lineTo(w - s, s)
      ..lineTo(w, s)
      ..lineTo(w, h - s)
      ..lineTo(w - s, h - s)
      ..lineTo(w - s, h)
      ..lineTo(s, h)
      ..lineTo(s, h - s)
      ..lineTo(0, h - s)
      ..close();
  }

  @override
  bool shouldReclip(PixelClipper oldClipper) => oldClipper.step != step;
}

/// A coloured box with pixel corners. The basic surface of the app.
class PixelBox extends StatelessWidget {
  const PixelBox({super.key, this.color = PvColors.surface2, this.step = 4, this.padding, this.width, this.height, this.child});

  final Color color;
  final double step;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: PixelClipper(step),
      child: Container(width: width, height: height, color: color, padding: padding, child: child),
    );
  }
}
