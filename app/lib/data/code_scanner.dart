import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The camera view that reads a connection QR. A door like [MediaPort]: the
/// phone uses the camera; tests and E2E (no camera on the emulator) script the codes.
abstract interface class CodeScanner {
  /// A live view that calls [onCode] with the text of each QR it reads.
  Widget view({required ValueChanged<String> onCode});
}

/// Scripted scanner: shows a box; each tap "reads" the next queued code.
class MemoryCodeScanner implements CodeScanner {
  MemoryCodeScanner([List<String> codes = const []]) : _codes = [...codes];

  final List<String> _codes;

  /// Queues a code for the next tap.
  void willScan(String code) => _codes.add(code);

  /// Key of the box to tap in tests.
  static const tapKey = ValueKey('scanner-fake');

  @override
  Widget view({required ValueChanged<String> onCode}) => GestureDetector(
    key: tapKey,
    behavior: HitTestBehavior.opaque,
    onTap: () {
      if (_codes.isNotEmpty) onCode(_codes.removeAt(0));
    },
    child: const SizedBox.expand(),
  );
}

/// Overridden in `buildApp`.
final codeScannerProvider = Provider<CodeScanner>((ref) => MemoryCodeScanner());
