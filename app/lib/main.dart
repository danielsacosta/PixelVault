import 'package:material_ui/material_ui.dart';

import 'app/bootstrap.dart';
import 'engine/rust_engine.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  runApp(buildApp(engine: const RustEngine()));
}
