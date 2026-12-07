import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/theme.dart';
import '../core/design/tokens.dart';
import '../data/media_port.dart';
import '../features/inbox/application/inbox_controller.dart';
import 'router.dart';
import 'routes.dart';

class PixelVaultApp extends ConsumerStatefulWidget {
  const PixelVaultApp({super.key});

  @override
  ConsumerState<PixelVaultApp> createState() => _PixelVaultAppState();
}

class _PixelVaultAppState extends ConsumerState<PixelVaultApp> {
  StreamSubscription<Uint8List>? _incoming;

  @override
  void initState() {
    super.initState();
    // A file shared to PixelVault from another app goes straight to reveal.
    _incoming = ref.read(mediaPortProvider).incoming.listen((file) {
      unawaited(ref.read(inboxProvider.notifier).receive(file));
      unawaited(ref.read(routerProvider).push(Routes.inbox));
    });
  }

  @override
  void dispose() {
    unawaited(_incoming?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'PixelVault',
      debugShowCheckedModeBanner: false,
      theme: buildPvTheme(),
      routerConfig: ref.watch(routerProvider),
      // Every text gets the app style, also in sheets and dialogs that sit
      // outside a Material (otherwise Flutter's yellow debug underline shows).
      builder: (_, child) => DefaultTextStyle(style: PvType.body, child: child ?? const SizedBox()),
    );
  }
}
