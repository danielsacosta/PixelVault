import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/theme.dart';
import 'router.dart';

class PixelVaultApp extends ConsumerWidget {
  const PixelVaultApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(title: 'PixelVault', debugShowCheckedModeBanner: false, theme: buildPvTheme(), routerConfig: ref.watch(routerProvider));
  }
}
