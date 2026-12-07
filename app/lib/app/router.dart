import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings_repository.dart';
import '../engine/engine_gateway.dart';
import '../features/connect/presentation/coming_soon_screen.dart';
import '../features/hide/presentation/hide_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/inbox/presentation/inbox_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/reveal/presentation/reveal_screen.dart';
import '../features/vault/presentation/vault_screen.dart';
import 'routes.dart';

Page<void> _fade(GoRouterState s, Widget child) => CustomTransitionPage<void>(
  key: s.pageKey,
  child: child,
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
        pageBuilder: (_, s) => _fade(s, HideScreen(format: MediaFormat.values.byName(s.pathParameters['format'] ?? 'image'))),
      ),
      GoRoute(
        path: '/reveal/:id',
        pageBuilder: (_, s) => _fade(s, RevealScreen(itemId: s.pathParameters['id']!)),
      ),
      GoRoute(
        path: Routes.connect,
        pageBuilder: (_, s) =>
            _fade(s, const ComingSoonScreen(title: 'Conectar', body: 'Comparte tu código en persona o invita a distancia con un primer secreto.')),
      ),
      GoRoute(
        path: Routes.request,
        pageBuilder: (_, s) => _fade(s, const ComingSoonScreen(title: 'Solicitud', body: 'Aquí decides si guardas a quien te mandó su primer secreto.')),
      ),
      GoRoute(
        path: Routes.parts,
        pageBuilder: (_, s) => _fade(s, const ComingSoonScreen(title: 'Partes', body: 'Junta las partes de tus amigos para abrir el secreto.')),
      ),
    ],
  );
});
