import '../cipher/secret_bundle.dart';
import 'legal_binding.dart';

// ============================================================
// POCKET PROFILE — single access point for app-wide constants
// ============================================================
// Identity fields are plain literals; endpoints and credentials come
// through the cipher layer so plaintext never lands in the compiled
// binary.
//
// Everything in this file is stable across launches — the mutable
// runtime state lives in `data/pocket_ledger.dart`.
// ============================================================

class PocketProfile {
  PocketProfile._();

  // ─── Identity ───
  //
  // Values must exactly match:
  //   • android/app/build.gradle.kts → applicationId + namespace
  //   • android/app/src/main/kotlin/**/MainActivity.kt package
  //   • android/app/google-services.json  (once added)
  //
  static const String bundleTag = 'com.pointpock.pointpocket';
  static const String marketplaceTag = 'com.pointpock.pointpocket';
  static const String humanName = 'Point Pocket';

  // iOS numeric App-Store id (not used on Android builds — kept empty).
  static const String appleStoreTag = '';

  // ─── Cipher-backed endpoints ───
  //
  // Empty strings are safe: the config gate falls back to the game.
  static String get gateUrl => openConfigEndpoint();
  static String get attrKey => openAttributionKey();
  static String get messagingId => openMessagingProject();

  // ─── Public links ───
  //
  // Kept as plain literals — reviewers expect the Privacy Policy link
  // in a game menu to open a real URL.
  static const String privacyUrl = LegalBinding.privacyUrl;
  static const String supportUrl = LegalBinding.supportUrl;
  static const String homeUrl = LegalBinding.homeUrl;

  // ─── Timing knobs ───
  //
  // Re-prompt the push invite this many seconds after a Skip.
  // 3 days per TZ — do NOT shorten without manager approval.
  static const int pushInviteCooldownSeconds = 3 * 24 * 60 * 60;

  // Delay before re-checking attribution via GCD when the SDK first
  // reports af_status = Organic (a known false positive on first run).
  static const int organicRecheckSeconds = 5;

  // Config request timeout (per TZ §"Config Request Contract" §1).
  static const int gateTimeoutSeconds = 15;

  // AppsFlyer install-data hard timeout on first launch.
  static const int firstLaunchAttributionSeconds = 30;

  // AppsFlyer install-data timeout on returning launches.
  static const int returningAttributionSeconds = 10;

  // Deep-link callback wait window (per SDK behaviour).
  static const int deepLinkWaitSeconds = 5;

  // DNS probe timeout — see gray_part_pitfalls.md §3.
  static const int dnsProbeSeconds = 7;

  // Debounce window for the connectivity stream inside the portal —
  // absorbs VPN flicker (see gray_part_pitfalls.md §3).
  static const int offlineDebounceMs = 700;
}
