import 'package:material_ui/material_ui.dart';

import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';

enum PvButtonTone { primary, secondary }

/// Full-width pixel button. 60 px tall primary, 52 px secondary.
class PvButton extends StatelessWidget {
  const PvButton({super.key, required this.label, required this.onPressed, this.tone = PvButtonTone.primary, this.leading});

  final String label;
  final VoidCallback? onPressed;
  final PvButtonTone tone;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final primary = tone == PvButtonTone.primary;
    final enabled = onPressed != null;
    return Semantics(
      identifier: semanticsId(key),
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.4,
          child: PixelBox(
            color: primary ? PvColors.accent : PvColors.surface2,
            height: primary ? 60 : 52,
            padding: EdgeInsets.symmetric(horizontal: primary ? PvSpace.l : PvSpace.s),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: PvSpace.s)],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PvType.body.copyWith(color: primary ? PvColors.bg : PvColors.ink, fontSize: primary ? 18 : 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
