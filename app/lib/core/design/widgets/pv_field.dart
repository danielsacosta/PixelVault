import 'package:material_ui/material_ui.dart';

import '../../testing/keys.dart';
import '../tokens.dart';
import 'pixel_box.dart';

/// Text field on a pixel surface. Grows with its text (no inner scroll).
class PvField extends StatelessWidget {
  const PvField({
    super.key,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.controller,
    this.obscure = false,
    this.multiline = false,
    this.autofocus = false,
  });

  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final bool obscure;

  /// Grows line by line as you type, starting at three lines.
  final bool multiline;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => PixelBox(
    color: PvColors.surface1,
    padding: const EdgeInsets.symmetric(horizontal: PvSpace.m + 2, vertical: PvSpace.xs),
    child: Semantics(
      identifier: semanticsId(key),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        obscureText: obscure,
        autofocus: autofocus,
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? null : 1,
        style: PvType.body,
        cursorColor: PvColors.accent,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          hintStyle: PvType.body.copyWith(color: PvColors.inkMuted),
        ),
      ),
    ),
  );
}
