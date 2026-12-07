import '../engine/engine_gateway.dart';

/// Route paths. Screens navigate only through these helpers.
abstract final class Routes {
  static const home = '/';
  static const onboarding = '/onboarding';
  static const vault = '/vault';
  static const connect = '/connect';
  static const request = '/request';
  static const parts = '/parts';
  static const inbox = '/inbox';
  static String hide(MediaFormat f) => '/hide/${f.name}';
  static String reveal(String id) => '/reveal/$id';
}
