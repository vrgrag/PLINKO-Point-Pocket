import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;

import '../cipher/secret_bundle.dart';

// ============================================================
// MASKED AGENT — http client wearing a real device user-agent
// ============================================================
// Every outbound request (config gate, GCD retry, notification image
// fetch) — and the WebView itself — shares one User-Agent string that
// mimics real Chrome on the actual device.
//
// The default Dart UA (`Dart/3.x`) or any WebView fallback (`… wv …`)
// would immediately fingerprint the shell. This class replaces both.
//
// The Chrome/WebKit version fragments come from `secret_bundle.dart`
// so they can be bumped per project without touching source code.
// ============================================================

class MaskedAgent extends http.BaseClient {
  MaskedAgent();

  final http.Client _inner = http.Client();
  String _ua = 'Mozilla/5.0';

  String get userAgent => _ua;

  /// Reads device info and assembles the User-Agent. Must be awaited
  /// once from `main()` BEFORE any bridge is instantiated.
  Future<void> prime() async {
    final String chrome = _pick(openChromeVersion(), '149.0.7258.145');
    final String webkit = _pick(openWebkitVersion(), '537.36');

    try {
      final DeviceInfoPlugin plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final AndroidDeviceInfo a = await plugin.androidInfo;
        final String buildTag = a.display.isNotEmpty ? a.display : a.id;
        _ua = 'Mozilla/5.0 (Linux; Android ${a.version.release}; '
            '${a.brand} ${a.model} Build/$buildTag) '
            'AppleWebKit/$webkit (KHTML, like Gecko) '
            'Chrome/$chrome Mobile Safari/$webkit';
      } else if (Platform.isIOS) {
        final IosDeviceInfo i = await plugin.iosInfo;
        final String os = i.systemVersion.replaceAll('.', '_');
        _ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS $os like Mac OS X) '
            'AppleWebKit/$webkit (KHTML, like Gecko) '
            'Version/${i.systemVersion} Mobile/15E148 Safari/$webkit';
      }
    } catch (_) {
      // Reasonable Android fallback if device_info fails.
      _ua = 'Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/UP1A.231005.007) '
          'AppleWebKit/$webkit (KHTML, like Gecko) '
          'Chrome/$chrome Mobile Safari/$webkit';
    }
  }

  static String _pick(String value, String fallback) =>
      value.isNotEmpty ? value : fallback;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.putIfAbsent('User-Agent', () => _ua);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// Process-wide http client shared by every relay.
final MaskedAgent maskedAgent = MaskedAgent();
