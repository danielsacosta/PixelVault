import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'pv_scaffold.dart';

/// The layout every screen uses (spec/05-design-system.md § Página):
///
/// - [header] stays fixed at the top.
/// - [body] is the page: image, text and fields scroll **together**, never
///   inside a box of their own. If it fits, nothing scrolls; [body] can then
///   use `Spacer` to push content apart, because it gets at least the
///   viewport height.
/// - [footer] (the actions) stays pinned at the bottom, above the keyboard.
///   A short fade marks where the page goes under it.
class PvPage extends StatefulWidget {
  const PvPage({super.key, this.header, required this.body, this.footer, this.bodyKey});

  final Widget? header;
  final Widget body;
  final Widget? footer;

  /// Key for the scrollable area (E2E scrolls it).
  final Key? bodyKey;

  @override
  State<PvPage> createState() => _PvPageState();
}

class _PvPageState extends State<PvPage> {
  static const _edge = PvSpace.l;

  /// Content hidden above / below the visible page: the fades show only then.
  bool _above = false;
  bool _below = false;

  bool _onMetrics(ScrollMetrics m) {
    final above = m.extentBefore > 0.5, below = m.extentAfter > 0.5;
    if (above != _above || below != _below) {
      // Metrics can change during layout: update after the frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _above = above;
          _below = below;
        });
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PvScaffold(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.header != null) Padding(padding: const EdgeInsets.fromLTRB(_edge, PvSpace.m, _edge, 0), child: widget.header),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: NotificationListener<ScrollMetricsNotification>(
                    onNotification: (n) => _onMetrics(n.metrics),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) => _onMetrics(n.metrics),
                      child: CustomScrollView(
                        key: widget.bodyKey,
                        slivers: [
                          // Padding inside the fill: a SliverPadding around it would
                          // add its bottom edge to the extent and make short pages scroll.
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Padding(padding: const EdgeInsets.all(_edge), child: widget.body),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: PvSpace.l,
                  child: _Fade(down: true, visible: _above),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: PvSpace.xl,
                  child: _Fade(down: false, visible: _below),
                ),
              ],
            ),
          ),
          if (widget.footer != null) Padding(padding: const EdgeInsets.fromLTRB(_edge, 0, _edge, _edge), child: widget.footer),
        ],
      ),
    );
  }
}

/// The background color fading out over the page edge.
class _Fade extends StatelessWidget {
  const _Fade({required this.down, required this.visible});

  final bool down;
  final bool visible;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: down ? Alignment.topCenter : Alignment.bottomCenter,
            end: down ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [PvColors.bg, PvColors.bg.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );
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
