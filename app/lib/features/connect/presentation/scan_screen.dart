import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets/back_square.dart';
import '../../../core/design/widgets/pixel_box.dart';
import '../../../core/design/widgets/pv_page.dart';
import '../../../core/testing/keys.dart';
import '../../../data/code_scanner.dart';

/// The camera, framed. The first code read goes back to Conectar.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  bool _done = false;

  void _onCode(String code) {
    if (_done || !mounted) return;
    _done = true;
    context.pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final scanner = ref.read(codeScannerProvider);
    return PvPage(
      key: PvKeys.scanner,
      header: PvHeader(
        leading: BackSquare(onPressed: context.back),
        title: 'Escanear',
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: PixelBox(
              color: PvColors.surface1,
              step: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  scanner.view(onCode: _onCode),
                  const IgnorePointer(child: CustomPaint(painter: _Corners())),
                ],
              ),
            ),
          ),
          const SizedBox(height: PvSpace.l),
          Text('Apunta al código de su pantalla.', textAlign: TextAlign.center, style: PvType.body),
          const SizedBox(height: PvSpace.xs),
          Text('Se lee solo.', textAlign: TextAlign.center, style: PvType.caption),
        ],
      ),
    );
  }
}

/// Pixel corner marks of the viewfinder.
class _Corners extends CustomPainter {
  const _Corners();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = PvColors.accent;
    const arm = 28.0, w = 6.0, inset = 20.0;
    final r = Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset);
    for (final (x, y, dx, dy) in [(r.left, r.top, 1.0, 1.0), (r.right, r.top, -1.0, 1.0), (r.left, r.bottom, 1.0, -1.0), (r.right, r.bottom, -1.0, -1.0)]) {
      canvas.drawRect(Rect.fromPoints(Offset(x, y), Offset(x + arm * dx, y + w * dy)), paint);
      canvas.drawRect(Rect.fromPoints(Offset(x, y), Offset(x + w * dx, y + arm * dy)), paint);
    }
  }

  @override
  bool shouldRepaint(_Corners oldDelegate) => false;
}
