import 'package:material_ui/material_ui.dart';

/// Every interactive element E2E tests touch has a stable key here.
/// Rule (spec/07-testing.md): add the key when you add the widget.
/// The key as a semantics identifier. Android exposes it as the view's
/// resource-id, which is what Maestro selects with `id:` on the real APK.
String? semanticsId(Key? key) => key is ValueKey<String> ? key.value : null;

abstract final class PvKeys {
  // shared
  static const back = Key('back');
  static const infoButton = Key('info-button');
  static const infoSheet = Key('info-sheet');
  static const infoClose = Key('info-close');

  // onboarding
  static const onboarding = Key('onboarding');
  static const onboardingNext = Key('onboarding-next');
  static const onboardingSkip = Key('onboarding-skip');
  static const onboardingStart = Key('onboarding-start');

  // home
  static const home = Key('home');
  static const prism = Key('prism');
  static Key petal(String format) => Key('petal-$format');
  static const homeReveal = Key('home-reveal');
  static const homeVault = Key('home-vault');
  static const homeConnect = Key('home-connect');

  // hide
  static const hide = Key('hide');
  static const hideMessage = Key('hide-message');
  static const hideNext = Key('hide-next');
  static const hideLoading = Key('hide-loading');
  static const lockPrev = Key('lock-prev');
  static const lockNext = Key('lock-next');
  static const lockName = Key('lock-name');
  static const lockPassword = Key('lock-password');
  static const lockHint = Key('lock-hint');
  static const sealHold = Key('seal-hold');
  static const sealTape = Key('seal-tape');
  static const sealCount = Key('seal-count');
  static const sealed = Key('sealed');
  static const sealedHome = Key('sealed-home');
  static const sealedShare = Key('sealed-share');
  static const sealedSave = Key('sealed-save');
  static const sealedVault = Key('sealed-vault');
  static const sealedNotice = Key('sealed-notice');
  static Key survival(String channel) => Key('survival-$channel');
  static const hidePick = Key('hide-pick');
  static Key lockTo(int i) => Key('lock-to-$i');
  static const lockConnect = Key('lock-connect');
  static Key lockTime(int i) => Key('lock-time-$i');

  // reveal
  static const reveal = Key('reveal');
  static const revealHold = Key('reveal-hold');
  static const revealKey = Key('reveal-key');
  static const revealKeySubmit = Key('reveal-key-submit');
  static const revealMessage = Key('reveal-message');
  static const revealTape = Key('reveal-tape');
  static const revealError = Key('reveal-error');
  static const revealReplay = Key('reveal-replay');
  static const revealShare = Key('reveal-share');
  static const revealDelete = Key('reveal-delete');
  static const revealDeleteConfirm = Key('reveal-delete-confirm');
  static const revealFrom = Key('reveal-from');
  static const revealRequest = Key('reveal-request');
  static const revealTime = Key('reveal-time');

  // inbox (reveal from a file)
  static const inbox = Key('inbox');
  static const inboxError = Key('inbox-error');
  static const inboxRetry = Key('inbox-retry');

  // vault
  static const vault = Key('vault');
  static Key vaultItem(int i) => Key('vault-item-$i');
  static const vaultEmpty = Key('vault-empty');

  // connect
  static const connect = Key('connect');
  static const connectName = Key('connect-name');
  static const connectNameSave = Key('connect-name-save');
  static const connectQr = Key('connect-qr');
  static const connectScan = Key('connect-scan');
  static const connectInvite = Key('connect-invite');
  static const connectNotice = Key('connect-notice');
  static Key connectItem(int i) => Key('connect-item-$i');
  static Key connectSend(int i) => Key('connect-send-$i');
  static Key connectRemove(int i) => Key('connect-remove-$i');
  static const connectRemoveConfirm = Key('connect-remove-confirm');
  static Key connectRequest(int i) => Key('connect-request-$i');
  static const scanner = Key('scanner');
  static const homeConnectBadge = Key('home-connect-badge');

  // request
  static const request = Key('request');
  static const requestSafety = Key('request-safety');
  static const requestAccept = Key('request-accept');
  static const requestDecline = Key('request-decline');

  // landing (lib/site)
  static const siteNav = Key('site-nav');
  static const siteDownload = Key('site-download');
  static const siteSource = Key('site-source');
  static const siteReleases = Key('site-releases');
  static Key siteCarrier(String kind) => Key('site-carrier-$kind');
  static Key siteRelease(String tag) => Key('site-release-$tag');
  static Key siteSection(String id) => Key('site-section-$id');
  static Key siteFaq(int i) => Key('site-faq-$i');
}
