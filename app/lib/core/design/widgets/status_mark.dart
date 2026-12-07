import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'pixel_box.dart';
import 'pixel_icon.dart';

/// A large pixel icon on a tile: the visual anchor of empty, waiting and
/// error states.
class StatusMark extends StatelessWidget {
  const StatusMark({super.key, required this.icon, this.tone = PvColors.accent});

  final List<List<int>> icon;
  final Color tone;

  @override
  Widget build(BuildContext context) => PixelBox(
    width: 96,
    height: 96,
    step: 6,
    color: PvColors.surface2,
    child: Center(child: PixelIcon(icon, size: 40, color: tone)),
  );
}
