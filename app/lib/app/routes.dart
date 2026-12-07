import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/engine_gateway.dart';

/// Route paths. Screens navigate only through these helpers.
abstract final class Routes {
  static const home = '/';
  static const onboarding = '/onboarding';
  static const vault = '/vault';
  static const connect = '/connect';
  static const scan = '/connect/scan';
  static const inbox = '/inbox';
  static String hide(MediaFormat f) => '/hide/${f.name}';
  static String hideFor(MediaFormat f, String connectionId) => '/hide/${f.name}?to=$connectionId';
  static String reveal(String id) => '/reveal/$id';
  static String request(String itemId) => '/request/$itemId';
}

/// Going back never fails: it pops when there is something under this screen
/// and otherwise lands on the prism (a screen reached with `go` or `replace`).
extension SafeBack on BuildContext {
  void back() {
    final router = GoRouter.of(this);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(Routes.home);
    }
  }
}
