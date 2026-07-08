import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'launch_lane.dart';

// ============================================================
// POCKET LEDGER — persistence layer
// ============================================================
// Plain flags live in SharedPreferences; content URLs live in
// FlutterSecureStorage (Keystore-backed on Android). Keys are terse
// so a `prefs` dump does not obviously reveal intent.
//
// The ledger is warmed up once in main() so the first frame of the
// entry gate can decide the route synchronously.
// ============================================================

class PocketLedger {
  PocketLedger({FlutterSecureStorage? sealed})
      : _sealed = sealed ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const String _kLane = 'pp_lane_r1';
  static const String _kCachedTarget = 'pp_ct_blob';
  static const String _kTargetTtl = 'pp_ct_ttl';
  static const String _kInviteWait = 'pp_invite_wait';
  static const String _kPushGrant = 'pp_push_ok';
  static const String _kPushOsBan = 'pp_push_osdeny';
  static const String _kPendingLink = 'pp_pending_blob';

  late final SharedPreferences _prefs;
  final FlutterSecureStorage _sealed;

  Future<void> warmUp() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ─── Launch lane ───

  LaunchLane readLane() => LaunchLane.parse(_prefs.getString(_kLane));

  Future<void> writeLane(LaunchLane lane) =>
      _prefs.setString(_kLane, lane.encode());

  // ─── Cached content link ───

  Future<String?> readCachedTarget() => _sealed.read(key: _kCachedTarget);

  Future<void> writeCachedTarget(String value) =>
      _sealed.write(key: _kCachedTarget, value: value);

  int? readTargetTtl() => _prefs.getInt(_kTargetTtl);

  Future<void> writeTargetTtl(int unixSeconds) =>
      _prefs.setInt(_kTargetTtl, unixSeconds);

  bool isTargetStale() {
    final int? ttl = readTargetTtl();
    if (ttl == null) return true;
    return _nowSec() >= ttl;
  }

  // ─── Push permission state ───

  bool isPushGranted() => _prefs.getBool(_kPushGrant) ?? false;

  Future<void> writePushGranted(bool value) =>
      _prefs.setBool(_kPushGrant, value);

  /// True once the user tapped Deny in the OS dialog. Android will not
  /// show that dialog again on the same install, so the invite screen
  /// must stop reappearing (see gray_part_pitfalls.md invariant).
  bool isPushOsBanned() => _prefs.getBool(_kPushOsBan) ?? false;

  Future<void> writePushOsBanned() => _prefs.setBool(_kPushOsBan, true);

  int? readInviteWait() => _prefs.getInt(_kInviteWait);

  Future<void> writeInviteWait(int unixSeconds) =>
      _prefs.setInt(_kInviteWait, unixSeconds);

  /// Decides whether the push-invite promo should be shown before
  /// the WebView.  Skip cooldown must be enforced.
  bool shouldOfferPushInvite() {
    if (isPushGranted()) return false;
    if (isPushOsBanned()) return false;
    final int? until = readInviteWait();
    if (until == null) return true;
    return _nowSec() >= until;
  }

  // ─── One-time push link ───

  Future<void> stashPendingLink(String? link) async {
    if (link == null) {
      await _sealed.delete(key: _kPendingLink);
    } else {
      await _sealed.write(key: _kPendingLink, value: link);
    }
  }

  /// Reads and clears the pending push link. Returns null when none.
  Future<String?> drainPendingLink() async {
    final String? link = await _sealed.read(key: _kPendingLink);
    if (link != null) await _sealed.delete(key: _kPendingLink);
    return link;
  }

  static int _nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
}
