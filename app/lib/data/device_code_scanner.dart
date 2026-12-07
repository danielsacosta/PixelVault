import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'code_scanner.dart';

/// Camera scanner (mobile_scanner). Only runs on a phone, so it is excluded
/// from coverage like `rust_engine.dart`; [MemoryCodeScanner] covers the flow.
class DeviceCodeScanner implements CodeScanner {
  const DeviceCodeScanner();

  @override
  Widget view({required ValueChanged<String> onCode}) => _Camera(onCode: onCode);
}

class _Camera extends StatefulWidget {
  const _Camera({required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MobileScanner(
    controller: _controller,
    onDetect: (capture) {
      final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().where((v) => v.isNotEmpty).firstOrNull;
      if (code != null) widget.onCode(code);
    },
  );
}
