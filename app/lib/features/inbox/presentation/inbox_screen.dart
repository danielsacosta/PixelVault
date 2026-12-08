import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pixel_icon.dart';
import '../../../core/design/widgets/pv_button.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/design/widgets/status_mark.dart';
import '../../../core/testing/keys.dart';
import '../application/inbox_controller.dart';

/// Between "I have a file" and the reveal: looks for the secret and either
/// opens it or says plainly why it cannot.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  @override
  void initState() {
    super.initState();
    // Opened from "Revelar": pick now. Opened by a shared file: already working.
    Future.microtask(() {
      final s = ref.read(inboxProvider);
      if (s.status == InboxStatus.idle) return ref.read(inboxProvider.notifier).pick();
      _act(s);
    });
  }

  void _act(InboxState s) {
    if (!mounted) return;
    switch (s.status) {
      case InboxStatus.received:
        ref.read(inboxProvider.notifier).reset();
        context.replace(Routes.reveal(s.itemId!));
      case InboxStatus.cancelled:
        ref.read(inboxProvider.notifier).reset();
        context.back();
      case InboxStatus.idle || InboxStatus.working || InboxStatus.failed:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(inboxProvider, (_, s) => _act(s));
    final s = ref.watch(inboxProvider);
    final failed = s.status == InboxStatus.failed;
    void leave() {
      ref.read(inboxProvider.notifier).reset();
      context.back();
    }

    return PvPage(
      key: PvKeys.inbox,
      header: PvHeader(
        leading: BackSquare(onPressed: leave),
        title: 'Revelar',
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          StatusMark(icon: failed ? PixelIcons.cross : PixelIcons.scan, tone: failed ? PvColors.sand : PvColors.accent),
          const SizedBox(height: PvSpace.l),
          Text(failed ? s.error! : 'Buscando el secreto…', key: failed ? PvKeys.inboxError : null, textAlign: TextAlign.center, style: PvType.body),
        ],
      ),
      footer: failed ? PvButton(key: PvKeys.inboxRetry, label: 'Elegir otro archivo', onPressed: () => ref.read(inboxProvider.notifier).pick()) : null,
    );
  }
}
