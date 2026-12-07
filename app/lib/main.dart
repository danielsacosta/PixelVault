import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/bootstrap.dart';
import 'data/device_media_port.dart';
import 'data/encrypted_storage.dart';
import 'data/key_store.dart';
import 'engine/rust_engine.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  const engine = RustEngine();
  final storage = await EncryptedStorage.open(root: await getApplicationSupportDirectory(), engine: engine, keys: const SecureKeyStore());
  runApp(await loadApp(engine: engine, storage: storage, media: DeviceMediaPort()));
}
