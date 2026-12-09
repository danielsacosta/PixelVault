import 'package:material_ui/material_ui.dart';

import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';
import 'pixel_icon.dart';

/// 44×44 pixel back button.
class BackSquare extends StatelessWidget {
  const BackSquare({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: semanticsId(PvKeys.back),
      button: true,
      label: 'Volver',
      child: GestureDetector(
        key: PvKeys.back,
        onTap: onPressed,
        child: const PixelBox(
          width: PvSpace.touch,
          height: PvSpace.touch,
          child: Center(child: PixelIcon(PixelIcons.arrowLeft, size: 14)),
        ),
      ),
    );
  }
}
