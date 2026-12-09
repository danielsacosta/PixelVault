import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelvault/core/testing/keys.dart';
import 'package:pixelvault/data/code_scanner.dart';
import 'package:pixelvault/engine/engine_gateway.dart';

/// Robots speak in user intent and hide finders. One line per gesture keeps
/// E2E specs short and their failure output tiny (spec/07-testing.md#e2e).
class AppRobot {
  AppRobot(this.t);

  final WidgetTester t;

  /// Real frames, real engine: pump short frames until [key] shows up.
  Future<void> waitFor(Key key, {Duration timeout = const Duration(seconds: 20)}) async {
    final end = DateTime.now().add(timeout);
    while (find.byKey(key).evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) fail('timeout waiting for $key · screen: ${_screen()}');
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Waits until [key] is gone (a page finished leaving).
  Future<void> waitGone(Key key, {Duration timeout = const Duration(seconds: 20)}) async {
    final end = DateTime.now().add(timeout);
    while (find.byKey(key).evaluate().isNotEmpty) {
      if (DateTime.now().isAfter(end)) fail('timeout waiting for $key to leave · screen: ${_screen()}');
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(Key key) async {
    await waitFor(key);
    // The page scrolls as a whole: actions may sit below the fold.
    await t.ensureVisible(find.byKey(key));
    await t.pump();
    await t.tap(find.byKey(key));
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<void> type(Key key, String text) async {
    await waitFor(key);
    // Re-focus first: on desktop the text connection can go stale after a
    // submit, and enterText would type into the previous client.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    // On a real device the integration binding talks to the system keyboard;
    // enterText only reaches the field through the test text input.
    if (!t.testTextInput.isRegistered) t.testTextInput.register();
    await t.tap(find.byKey(key));
    await t.pump();
    await t.enterText(find.byKey(key), text);
    await t.pump();
  }

  /// Holds until [until] appears (PV_FAST_MOTION makes holds ~8× shorter).
  Future<void> holdUntil(Key key, Key until) async {
    await waitFor(key);
    await t.ensureVisible(find.byKey(key));
    await t.pump();
    final g = await t.startGesture(t.getCenter(find.byKey(key)));
    try {
      await waitFor(until, timeout: const Duration(seconds: 90));
    } finally {
      await g.up();
    }
  }

  Future<void> hideImage(String message, {String? password, String hint = ''}) => hide(MediaFormat.image, message, password: password, hint: hint);

  /// Esconder in a photo, audio or video: picks it, writes [message], turns
  /// the lock ("Clave" with [password], or "Tiempo" with [time]) and seals.
  Future<void> hide(MediaFormat format, String message, {String? password, String hint = '', int? time}) async {
    await tap(PvKeys.prism);
    await tap(PvKeys.petal(format.name));
    await tap(PvKeys.hidePick);
    await waitForText('Te quedan', timeout: const Duration(seconds: 60));
    await type(PvKeys.hideMessage, message);
    await tap(PvKeys.hideNext);
    if (password != null) {
      await tap(PvKeys.lockNext);
      await type(PvKeys.lockHint, hint);
      await type(PvKeys.lockPassword, password);
    }
    if (time != null) {
      for (var i = 0; i < 3; i++) {
        await tap(PvKeys.lockNext);
      }
      await tap(PvKeys.lockTime(time));
    }
    await tap(PvKeys.hideNext);
    await holdUntil(PvKeys.sealHold, PvKeys.sealed);
  }

  /// From Conectar: opens the scanner and "reads" [code] (queued on [scanner]).
  Future<void> scan(MemoryCodeScanner scanner, String code) async {
    scanner.willScan(code);
    await tap(PvKeys.connectScan);
    await tap(MemoryCodeScanner.tapKey);
    await waitFor(PvKeys.connectNotice);
  }

  /// In hide, opened for a connection: Solo para is already chosen.
  Future<void> sealForConnection(String message) async {
    await tap(PvKeys.hidePick);
    await waitForText('Te quedan');
    await type(PvKeys.hideMessage, message);
    await tap(PvKeys.hideNext);
    await waitForText('Solo para');
    await tap(PvKeys.hideNext);
    await holdUntil(PvKeys.sealHold, PvKeys.sealed);
  }

  Future<void> openNewest() async {
    await tap(PvKeys.sealedHome);
    await tap(PvKeys.homeVault);
    await tap(PvKeys.vaultItem(0));
  }

  Future<void> unlock(String password) async {
    await type(PvKeys.revealKey, password);
    await tap(PvKeys.revealKeySubmit);
  }

  Future<void> revealAll() => holdUntil(PvKeys.revealHold, PvKeys.revealReplay);

  /// Visible texts, one line: a cheap "screenshot" for failure output.
  String _screen() => find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().take(20).join(' | ');

  void seesText(String text, {int times = 1}) => expect(find.text(text), findsNWidgets(times));

  /// Waits until some visible text starts with [prefix].
  Future<void> waitForText(String prefix, {Duration timeout = const Duration(seconds: 20)}) async {
    final end = DateTime.now().add(timeout);
    final finder = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith(prefix));
    while (finder.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) fail('timeout waiting for "$prefix" · screen: ${_screen()}');
      await t.pump(const Duration(milliseconds: 100));
    }
  }
}
