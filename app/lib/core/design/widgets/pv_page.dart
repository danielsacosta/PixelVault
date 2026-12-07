import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'pv_scaffold.dart';

/// The layout every screen uses (spec/05-design-system.md § Página).
///
/// The whole screen is **one** page: [header], [body] and [footer] scroll
/// together. Nothing is pinned and nothing scrolls inside a box of its own.
/// - If it fits, nothing moves: [body] gets the space left over (it can use
///   `Spacer`), so the actions sit at the bottom of the screen.
/// - If it does not fit, the whole page scrolls and the actions come last.
/// - When the keyboard opens for a field, the page moves up so the field and
///   the actions under it are both visible.
class PvPage extends StatefulWidget {
  const PvPage({super.key, this.header, required this.body, this.footer, this.bodyKey});

  final Widget? header;
  final Widget body;
  final Widget? footer;

  /// Key for the scrollable page (tests and E2E scroll it).
  final Key? bodyKey;

  @override
  State<PvPage> createState() => _PvPageState();
}

class _PvPageState extends State<PvPage> with WidgetsBindingObserver {
  static const _edge = PvSpace.l;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  /// The keyboard changes the window insets frame by frame: follow it.
  @override
  void didChangeMetrics() => WidgetsBinding.instance.addPostFrameCallback((_) => _showActions());

  /// With a field of this page focused and the keyboard up, scrolls down as
  /// far as the actions (the end of the page) while keeping the field's top
  /// in view. Only ever pushes the page up, never back down.
  void _showActions() {
    if (!mounted || !_scroll.hasClients) return;
    if (MediaQuery.viewInsetsOf(context).bottom <= 0) return;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted || focused.findAncestorStateOfType<_PvPageState>() != this) return;
    final box = focused.findRenderObject();
    final viewport = box == null ? null : RenderAbstractViewport.maybeOf(box);
    if (box == null || viewport == null) return;
    final fieldTop = viewport.getOffsetToReveal(box, 0).offset - PvSpace.m;
    final p = _scroll.position;
    final target = fieldTop.clamp(p.pixels, p.maxScrollExtent);
    if (target > p.pixels) _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return PvScaffold(
      padding: EdgeInsets.zero,
      child: CustomScrollView(
        key: widget.bodyKey,
        controller: _scroll,
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_edge, PvSpace.m, _edge, _edge),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.header != null) ...[widget.header!, const SizedBox(height: _edge)],
                  Expanded(child: widget.body),
                  if (widget.footer != null) ...[const SizedBox(height: _edge), widget.footer!],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Header row: a leading control, a centred title and trailing controls, all
/// on one 44 px line so every screen starts the same way.
class PvHeader extends StatelessWidget {
  const PvHeader({super.key, this.leading, this.title, this.trailing = const []});

  final Widget? leading;
  final String? title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: PvSpace.touch,
    child: Row(
      children: [
        ?leading,
        if (leading != null) const SizedBox(width: PvSpace.m),
        Expanded(
          child: title == null ? const SizedBox() : Text(title!, style: PvType.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        for (var i = 0; i < trailing.length; i++) ...[if (i > 0) const SizedBox(width: PvSpace.s), trailing[i]],
      ],
    ),
  );
}
