import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings_repository.dart';
import '../engine/engine_gateway.dart';
import '../features/connect/presentation/connect_screen.dart';
import '../features/connect/presentation/request_screen.dart';
import '../features/connect/presentation/scan_screen.dart';
import '../features/hide/presentation/hide_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/inbox/presentation/inbox_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/reveal/presentation/reveal_screen.dart';
import '../features/vault/presentation/vault_screen.dart';
import 'routes.dart';

Page<void> _fade(GoRouterState s, Widget child) => CustomTransitionPage<void>(
  key: s.pageKey,
  child: _BackToPrism(isHome: s.uri.path == Routes.home, child: child),
  transitionDuration: const Duration(milliseconds: 300),
  transitionsBuilder: (_, a, _, c) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
    child: c,
  ),
);

final routerProvider = Provider<GoRouter>((ref) {
  final onboarded = ref.read(settingsProvider).onboardingDone;
  return GoRouter(
    initialLocation: onboarded ? Routes.home : Routes.onboarding,
    routes: [
      GoRoute(path: Routes.home, pageBuilder: (_, s) => _fade(s, const HomeScreen())),
      GoRoute(path: Routes.onboarding, pageBuilder: (_, s) => _fade(s, const OnboardingScreen())),
      GoRoute(path: Routes.vault, pageBuilder: (_, s) => _fade(s, const VaultScreen())),
      GoRoute(path: Routes.inbox, pageBuilder: (_, s) => _fade(s, const InboxScreen())),
      GoRoute(
        path: '/hide/:format',
        pageBuilder: (_, s) => _fade(s, HideScreen(format: MediaFormat.values.byName(s.pathParameters['format'] ?? 'image'), to: s.uri.queryParameters['to'])),
      ),
      GoRoute(
        path: '/reveal/:id',
        pageBuilder: (_, s) => _fade(s, RevealScreen(itemId: s.pathParameters['id']!)),
      ),
      GoRoute(path: Routes.connect, pageBuilder: (_, s) => _fade(s, const ConnectScreen())),
      GoRoute(path: Routes.scan, pageBuilder: (_, s) => _fade(s, const ScanScreen())),
      GoRoute(
        path: '/request/:id',
        pageBuilder: (_, s) => _fade(s, RequestScreen(itemId: s.pathParameters['id']!)),
      ),
    ],
  );
});

/// The system back gesture on a screen with nothing under it (opened with
/// `go` or `replace`) goes to the prism instead of closing the app.
class _BackToPrism extends StatelessWidget {
  const _BackToPrism({required this.isHome, required this.child});

  final bool isHome;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alone = !(ModalRoute.of(context)?.canPop ?? false);
    return PopScope(
      canPop: isHome || !alone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) GoRouter.of(context).go(Routes.home);
      },
      child: child,
    );
  }
}
