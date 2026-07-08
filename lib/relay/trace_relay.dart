import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../cipher/secret_bundle.dart';
import '../vault_core/pocket_profile.dart';
import 'masked_agent.dart';

// ============================================================
// TRACE RELAY — AppsFlyer attribution + deep-link collector
// ============================================================
// Collects three payloads:
//   • onInstallConversionData (attribution)
//   • onAppOpenAttribution    (returning-user attribution)
//   • onDeepLinking           (UDL / one-link)
// then folds them into the config-gate request body via
// `assembleBody()` (see §Config Request Contract in the guide).
//
// Organic false-positive guard:
//   AppsFlyer occasionally reports af_status == "Organic" on the FIRST
//   conversion callback for genuinely paid installs (SDK race).  On
//   that signal we wait `organicRecheckSeconds`, then re-query the GCD
//   endpoint to obtain the real attribution.
//
// When the AppsFlyer dev key is empty (fresh template), the bridge
// completes its futures immediately so the entry gate does not stall
// for 30 s before falling back to the game.
// ============================================================

class TraceRelay {
  AppsflyerSdk? _sdk;

  Map<String, dynamic>? _install;
  Map<String, dynamic>? _appOpen;
  Map<String, dynamic>? _deepLink;

  final Completer<Map<String, dynamic>> _installGate =
      Completer<Map<String, dynamic>>();
  final Completer<void> _deepLinkGate = Completer<void>();

  bool _kindled = false;

  /// Initialises the AppsFlyer SDK and wires callbacks. Safe to call
  /// multiple times (subsequent invocations are no-ops).
  Future<void> kindle() async {
    if (_kindled) return;
    _kindled = true;

    final String key = PocketProfile.attrKey;
    if (key.isEmpty) {
      _completeInstall(<String, dynamic>{});
      _completeDeepLink();
      return;
    }

    final AppsFlyerOptions opts = AppsFlyerOptions(
      afDevKey: key,
      appId: PocketProfile.appleStoreTag,
      showDebug: kDebugMode,
      timeToWaitForATTUserAuthorization: 10,
    );

    final AppsflyerSdk sdk = AppsflyerSdk(opts);
    _sdk = sdk;

    sdk.onInstallConversionData((dynamic res) async {
      final Map<String, dynamic> body = _flatten(res);
      final String? status = body['af_status']?.toString();
      if (status == 'Organic') {
        await Future<void>.delayed(
          Duration(seconds: PocketProfile.organicRecheckSeconds),
        );
        final Map<String, dynamic>? refresh = await _gcdRefresh();
        _install = refresh ?? body;
      } else {
        _install = body;
      }
      _completeInstall(_install ?? <String, dynamic>{});
    });

    sdk.onAppOpenAttribution((dynamic res) {
      _appOpen = _flatten(res);
    });

    sdk.onDeepLinking((DeepLinkResult result) {
      final Map<String, dynamic>? click = result.deepLink?.clickEvent;
      if (click != null) {
        _deepLink = Map<String, dynamic>.from(click);
      }
      _completeDeepLink();
    });

    try {
      await sdk.initSdk(
        registerConversionDataCallback: true,
        registerOnAppOpenAttributionCallback: true,
        registerOnDeepLinkingCallback: true,
      );
    } catch (_) {
      _completeInstall(<String, dynamic>{});
      _completeDeepLink();
    }
  }

  /// Waits up to [seconds] for the install-conversion callback.
  Future<Map<String, dynamic>> awaitInstall({int seconds = 30}) {
    return _installGate.future.timeout(
      Duration(seconds: seconds),
      onTimeout: () => <String, dynamic>{},
    );
  }

  /// Waits up to `deepLinkWaitSeconds` for the deep-link callback.
  Future<void> awaitDeepLink() {
    return _deepLinkGate.future.timeout(
      Duration(seconds: PocketProfile.deepLinkWaitSeconds),
      onTimeout: () {},
    );
  }

  Future<String?> deviceUid() async {
    if (_sdk == null) return null;
    try {
      return await _sdk!.getAppsFlyerUID();
    } catch (_) {
      return null;
    }
  }

  /// Builds the merged config-gate body (see §Config Request Contract).
  Future<Map<String, dynamic>> assembleBody({
    required String locale,
    String? pushToken,
  }) async {
    final Map<String, dynamic> merged = <String, dynamic>{};

    if (_install != null) merged.addAll(_install!);
    _appOpen?.forEach(
      (String k, dynamic v) => merged.putIfAbsent(k, () => v),
    );
    _deepLink?.forEach(
      (String k, dynamic v) => merged.putIfAbsent(k, () => v),
    );

    // Device-side fields overwrite duplicates last.
    merged['af_id'] = await deviceUid() ?? '';
    merged['bundle_id'] = PocketProfile.bundleTag;
    merged['os'] = Platform.isAndroid ? 'Android' : 'iOS';
    merged['store_id'] = PocketProfile.marketplaceTag;
    merged['locale'] = locale;

    // Never send empty push_token — omit the key entirely if unknown.
    if (pushToken != null && pushToken.isNotEmpty) {
      merged['push_token'] = pushToken;
    }
    final String project = PocketProfile.messagingId;
    if (project.isNotEmpty) {
      merged['firebase_project_id'] = project;
    }

    if (kDebugMode) {
      debugPrint('[TraceRelay] gate body: ${jsonEncode(merged)}');
    }
    return merged;
  }

  Future<Map<String, dynamic>?> _gcdRefresh() async {
    try {
      final String? deviceId = await deviceUid();
      if (deviceId == null) return null;
      final String appId = Platform.isIOS
          ? PocketProfile.appleStoreTag
          : PocketProfile.bundleTag;
      final String url = openGcdUrl(appId, deviceId);
      if (url.isEmpty) return null;

      final http.Response res = await maskedAgent
          .get(
            Uri.parse(url),
            headers: <String, String>{
              'authorization': 'Bearer ${PocketProfile.attrKey}',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  void _completeInstall(Map<String, dynamic> data) {
    if (!_installGate.isCompleted) _installGate.complete(data);
  }

  void _completeDeepLink() {
    if (!_deepLinkGate.isCompleted) _deepLinkGate.complete();
  }

  static Map<String, dynamic> _flatten(dynamic res) {
    if (res is! Map) return <String, dynamic>{};
    final dynamic inner = res['payload'] ?? res['data'] ?? res;
    if (inner is Map) {
      return inner.map(
        (dynamic k, dynamic v) =>
            MapEntry<String, dynamic>(k.toString(), v),
      );
    }
    return <String, dynamic>{};
  }
}
