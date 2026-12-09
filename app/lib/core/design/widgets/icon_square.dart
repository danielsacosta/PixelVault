import 'package:material_ui/material_ui.dart';

import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';
import 'pixel_icon.dart';

/// 44×44 pixel button with one icon, for secondary actions in a header.
class IconSquare extends StatelessWidget {
  const IconSquare({super.key, required this.icon, required this.label, required this.onPressed});

  final List<List<int>> icon;

  /// Read by screen readers; the icon carries no text.
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: semanticsId(key),
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        child: PixelBox(
          width: PvSpace.touch,
          height: PvSpace.touch,
          child: Center(child: PixelIcon(icon, size: 16, color: PvColors.accent)),
        ),
      ),
    );
  }
}
