import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../data/pocket_ledger.dart';
import '../relay/alert_relay.dart';
import '../relay/masked_agent.dart';
import '../relay/pulse_sensor.dart';
import '../vault_core/pocket_profile.dart';
import 'no_signal_screen.dart';

// ============================================================
// PORTAL SCREEN — immersive full-screen WebView (gray content)
// ============================================================
// Hosts the content link with:
//   • forged device UA (Chrome/149…)
//   • both orientations, immersive system UI
//   • external-scheme hand-off to the OS
//   • redirect-loop recovery (up to 3 retries)
//   • connectivity watchdog with 700ms debounce
//   • warm push link swap in place
//   • native file-picker bridge over MethodChannel
//   • third-party cookies + inline media autoplay
//   • JS safe-area killer + keyboard scroll fix
// ============================================================

class PortalScreen extends StatefulWidget {
  const PortalScreen({
    super.key,
    required this.target,
    required this.ledger,
    required this.alerts,
    required this.pulse,
  });

  final String target;
  final PocketLedger ledger;
  final AlertRelay alerts;
  final PulseSensor pulse;

  @override
  State<PortalScreen> createState() => _PortalScreenState();
}

class _PortalScreenState extends State<PortalScreen>
    with WidgetsBindingObserver {
  late final WebViewController _web;

  bool _showSpinner = true;
  bool _wentOffline = false;
  String? _lastMainFrame;
  int _redirectRetries = 0;

  StreamSubscription<List<ConnectivityResult>>? _pulseSub;
  Timer? _offlineDebounce;

  // Method-channel bridge for file uploads (see MainActivity.kt).
  static const MethodChannel _uploadBridge =
      MethodChannel('pocket/native_pick');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _sinkSystemUi();
    _wireWebView();

    widget.alerts.onDeliver = (String link) {
      if (mounted) _web.loadRequest(Uri.parse(link));
    };

    _pulseSub =
        widget.pulse.pulse.listen((List<ConnectivityResult> statuses) {
      final bool allNone = statuses.isNotEmpty &&
          statuses.every(
            (ConnectivityResult s) => s == ConnectivityResult.none,
          );
      if (!allNone) {
        _offlineDebounce?.cancel();
        return;
      }
      // Debounce to swallow the VPN flicker (see pitfalls §3).
      _offlineDebounce?.cancel();
      _offlineDebounce = Timer(
        Duration(milliseconds: PocketProfile.offlineDebounceMs),
        _snapOffline,
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sinkSystemUi();
  }

  void _sinkSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _wireWebView() {
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(maskedAgent.userAgent)
      ..setBackgroundColor(const Color(0xFF0A0420))
      ..enableZoom(false)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _showSpinner = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _showSpinner = false);
          _redirectRetries = 0;
          _injectSafeAreaTamer();
          _injectKeyboardScroll();
        },
        onWebResourceError: (WebResourceError err) {
          if (err.isForMainFrame != true) return;
          final String d = err.description.toLowerCase();

          // Redirect-loop soft-retry first.
          final bool loop = d.contains('too_many_redirects') ||
              d.contains('too many redirects') ||
              err.errorCode == -1007 ||
              err.errorCode == -9;
          if (loop && _lastMainFrame != null && _redirectRetries < 3) {
            _redirectRetries++;
            _web.loadRequest(Uri.parse(_lastMainFrame!));
            return;
          }

          // Cover the WebView with our spinner IMMEDIATELY so Android's
          // native error page never flashes (see pitfalls §4).
          if (mounted) setState(() => _showSpinner = true);

          final bool dnsOrDisconnect =
              d.contains('name_not_resolved') ||
                  d.contains('internet_disconnected') ||
                  d.contains('network_changed') ||
                  err.errorCode == -105 ||
                  err.errorCode == -106 ||
                  err.errorCode == -21;
          if (dnsOrDisconnect) {
            _snapOffline();
          } else {
            _guardOffline();
          }
        },
        onNavigationRequest: (NavigationRequest req) {
          final Uri? uri = Uri.tryParse(req.url);
          if (uri == null) return NavigationDecision.prevent;
          const Set<String> inApp = <String>{
            'http',
            'https',
            'about',
            'data',
            'blob',
          };
          if (inApp.contains(uri.scheme)) {
            if (req.isMainFrame) _lastMainFrame = req.url;
            return NavigationDecision.navigate;
          }
          _openInSystem(uri);
          return NavigationDecision.prevent;
        },
      ));

    _tuneAndroid();
    _web.loadRequest(Uri.parse(widget.target));
  }

  void _tuneAndroid() {
    if (!Platform.isAndroid) return;
    if (_web.platform is! AndroidWebViewController) return;
    final AndroidWebViewController a =
        _web.platform as AndroidWebViewController;

    // Inline autoplay video (no full-screen takeover, no tap-to-start).
    a.setMediaPlaybackRequiresUserGesture(false);

    // Auto-grant EME / MIDI / camera / mic permission prompts.
    a.setOnPlatformPermissionRequest(
      (PlatformWebViewPermissionRequest req) => req.grant(),
    );

    // <input type="file"> bridge — dependency-free, no file_picker.
    a.setOnShowFileSelector(_pickFiles);

    // Third-party cookies are required for OAuth / payment sessions
    // to survive redirects back to the partner domain.
    final AndroidWebViewCookieManager cookies = AndroidWebViewCookieManager(
      AndroidWebViewCookieManagerCreationParams
          .fromPlatformWebViewCookieManagerCreationParams(
        const PlatformWebViewCookieManagerCreationParams(),
      ),
    );
    cookies.setAcceptThirdPartyCookies(a, true);
  }

  Future<List<String>> _pickFiles(FileSelectorParams params) async {
    try {
      final List<Object?>? picked = await _uploadBridge
          .invokeMethod<List<Object?>>('pick', <String, Object>{
        'multiple': params.mode == FileSelectorMode.openMultiple,
        'mimeTypes': params.acceptTypes
            .where((String t) => t.trim().isNotEmpty)
            .toList(),
      });
      if (picked == null) return const <String>[];
      return picked.whereType<String>().toList();
    } catch (_) {
      return const <String>[];
    }
  }

  Future<void> _openInSystem(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  // Probe-then-show — used for transient WebView errors.
  Future<void> _guardOffline() async {
    if (_wentOffline) return;
    final bool online = await widget.pulse.isReachable();
    if (online) {
      if (mounted) setState(() => _showSpinner = false);
      return;
    }
    _snapOffline();
  }

  // Synchronous swap into the No-Signal screen. Retry rebuilds this
  // WebView at the last known main-frame URL.
  void _snapOffline() {
    if (_wentOffline || !mounted) return;
    _wentOffline = true;
    final String current = _lastMainFrame ?? widget.target;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NoSignalScreen(
          onRetry: (_) => PortalScreen(
            target: current,
            ledger: widget.ledger,
            alerts: widget.alerts,
            pulse: widget.pulse,
          ),
        ),
      ),
    );
  }

  // JS: keep focused inputs above the keyboard. Uses behavior:'auto'
  // + one delayed pass to avoid fighting the keyboard animation.
  // (See webview_safe_area_injection.mdc + pitfalls §3-B for the
  // reasoning behind the timing constants.)
  void _injectKeyboardScroll() {
    _web.runJavaScript(r'''
(function(){
  if (window.__pkKb) return; window.__pkKb = true;
  function isField(el){
    return el && (el.tagName==='INPUT' || el.tagName==='TEXTAREA' || el.isContentEditable);
  }
  function bring(){
    var el = document.activeElement;
    if (!isField(el)) return;
    var vp = window.visualViewport;
    if (vp){
      var r = el.getBoundingClientRect();
      var floor = vp.offsetTop + vp.height;
      if (r.bottom > floor - 20 || r.top < vp.offsetTop){
        el.scrollIntoView({behavior:'auto', block:'nearest'});
      }
    } else {
      el.scrollIntoView({behavior:'auto', block:'nearest'});
    }
  }
  document.addEventListener('focusin', function(e){
    if (isField(e.target)) setTimeout(bring, 340);
  });
  if (window.visualViewport){
    var prev = window.visualViewport.height;
    window.visualViewport.addEventListener('resize', function(){
      var h = window.visualViewport.height;
      if (h < prev) setTimeout(bring, 120);
      prev = h;
    });
  }
})();
''');
  }

  // JS: null the site's safe-area CSS variables so nothing draws a
  // blank strip under the camera notch. IMPORTANT — do NOT zero
  // `padding-left` / `padding-right` on `html/body/#app/#root`
  // (see webview_safe_area_injection.mdc — that squashes the site).
  // Only touch known top-spacer classes.
  void _injectSafeAreaTamer() {
    _web.runJavaScript(r'''
(function(){
  if (window.__pkSa) return; window.__pkSa = true;
  var STYLE_ID = '__pk_sa';
  var CSS =
    ':root{'
      + '--safe-area-inset-top:0px!important;'
      + '--safe-area-inset-right:0px!important;'
      + '--safe-area-inset-bottom:0px!important;'
      + '--safe-area-inset-left:0px!important;'
      + '--sat:0px!important;--sar:0px!important;'
      + '--sab:0px!important;--sal:0px!important;'
      + '--safe-top:0px!important;--safe-bottom:0px!important;'
      + '--safe-left:0px!important;--safe-right:0px!important;'
    + '}'
    + '.gameview-mobile-header,.app-header,.js-safe-top{'
      + 'padding-top:0!important;'
      + 'margin-top:0!important;'
    + '}';
  function kbOpen(){
    if (!window.visualViewport) return false;
    return window.visualViewport.height < window.innerHeight * 0.75;
  }
  function apply(){
    if (kbOpen()) return;
    var head = document.head || document.documentElement;
    if (!head) return;
    var meta = document.querySelector('meta[name="viewport"]');
    if (meta && !/viewport-fit\s*=\s*contain/i.test(meta.getAttribute('content') || '')){
      var c = (meta.getAttribute('content') || '')
        .replace(/,?\s*viewport-fit\s*=\s*\w+/ig, '').trim();
      meta.setAttribute('content', c + (c ? ', ' : '') + 'viewport-fit=contain');
    }
    var el = document.getElementById(STYLE_ID);
    if (!el){
      el = document.createElement('style');
      el.id = STYLE_ID;
      head.appendChild(el);
    }
    if (el.textContent !== CSS) el.textContent = CSS;
  }
  apply();
  ['pushState','replaceState'].forEach(function(fn){
    var orig = history[fn];
    history[fn] = function(){
      var r = orig.apply(this, arguments);
      setTimeout(apply, 80);
      setTimeout(apply, 400);
      return r;
    };
  });
  window.addEventListener('popstate', function(){ setTimeout(apply, 80); });
  setInterval(apply, 2500);
})();
''');
  }

  Future<void> _walkBack() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseSub?.cancel();
    _offlineDebounce?.cancel();
    widget.alerts.onDeliver = null;
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final bool landscape = mq.orientation == Orientation.landscape;

    // Cutout-safe padding on BOTH orientations (see pitfalls §14).
    final EdgeInsets safe = landscape
        ? EdgeInsets.only(
            left: mq.viewPadding.left,
            right: mq.viewPadding.right,
            top: mq.viewPadding.top,
          )
        : EdgeInsets.only(top: mq.viewPadding.top);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) async {
        if (!didPop) await _walkBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // adjustResize in the Manifest is what handles the keyboard —
        // Flutter must NOT also resize, or the two systems fight
        // (pitfalls §1 keyboard + §10).
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Padding(
              padding: safe,
              child: WebViewWidget(controller: _web),
            ),
            if (_showSpinner)
              const ColoredBox(
                color: Color(0xA0000000),
                child: Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFFFFAA1D),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
