import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pv_scaffold.dart';
import '../../../core/mascot/vix_sprite.dart';
import '../../../core/testing/keys.dart';

/// Placeholder for screens designed but scheduled for later milestones.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return PvScaffold(
      child: Column(
        key: PvKeys.comingSoon,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BackSquare(onPressed: () => context.pop()),
              const SizedBox(width: PvSpace.m),
              Text(title, style: PvType.heading),
            ],
          ),
          const Spacer(),
          const Center(child: VixSprite(mood: VixMood.curious, size: 120)),
          const SizedBox(height: PvSpace.l),
          Text('Muy pronto', style: PvType.title),
          const SizedBox(height: PvSpace.s),
          Text(body, style: PvType.body.copyWith(color: PvColors.inkMuted)),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}
