import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../bridge/insight.dart';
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

  // Clarity funnel flags. `_offerReached` flips once the offer actually
  // loaded — used to distinguish "never reached" errors from
  // "load-then-broke" errors.  `_pageHadError` is reset each navigation
  // so a mid-load failure can never flip `_offerReached` on the next
  // (unrelated) onPageFinished.
  bool _offerReached = false;
  bool _pageHadError = false;

  StreamSubscription<List<ConnectivityResult>>? _pulseSub;
  Timer? _offlineDebounce;

  // Method-channel bridge for file uploads (see MainActivity.kt).
  static const MethodChannel _uploadBridge =
      MethodChannel('pocket/native_pick');

  @override
  void initState() {
    super.initState();
    Insight.screen('web');
    Insight.event('web_open');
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
    if (state == AppLifecycleState.resumed) {
      _sinkSystemUi();
      Insight.event('web_foreground');
    } else if (state == AppLifecycleState.paused) {
      // Paused while inside the WebView is the clearest drop-off marker —
      // combine with `last_screen=web` in the dashboard.
      Insight.event('web_background');
    }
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
      ..addJavaScriptChannel(
        'AegisInsight',
        onMessageReceived: (JavaScriptMessage m) => _onWebSignal(m.message),
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _showSpinner = true);
          _pageHadError = false;
        },
        onPageFinished: (String url) {
          if (mounted) setState(() => _showSpinner = false);
          _redirectRetries = 0;
          _injectSafeAreaTamer();
          _injectKeyboardScroll();
          _installInsightProbe();
          _trackWebPage(url);
        },
        onWebResourceError: (WebResourceError err) {
          if (err.isForMainFrame != true) return;
          _pageHadError = true;
          final String d = err.description.toLowerCase();

          final String reason = _classifyWebError(err);
          final String failed = _lastMainFrame ?? widget.target;
          final String host = Uri.tryParse(failed)?.host ?? '';
          Insight.event('web_error');
          Insight.tag('web_error_reason', reason);
          Insight.tag(
              'web_last_error', '${err.errorCode}:${err.description}');
          if (host.isNotEmpty) Insight.tag('web_error_host', host);
          if (!_offerReached) {
            Insight.event('web_offer_unreachable');
            Insight.tag('offer_reached', 'false');
            Insight.tag('offer_unreachable_reason', reason);
          } else {
            Insight.event('web_error_after_load');
          }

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
          // Non-http scheme = the site handed us off to another app
          // (payment intent, wallet, tg://, mailto:, etc.). Record it
          // so we can measure how many deposits leave through native.
          Insight.event('web_external');
          Insight.tag('web_external_scheme', uri.scheme);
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

  // ─── Clarity funnel helpers ───

  static final RegExp _depositRx = RegExp(
    r'(deposit|cashier|top.?up|replenish|payment|checkout|wallet|пополн|депозит|касс|оплат|внести|платеж)',
    caseSensitive: false,
  );
  static final RegExp _registerRx = RegExp(
    r'(sign.?up|regist|create.?account|onboarding|регистрац|зарегистр)',
    caseSensitive: false,
  );
  static final RegExp _loginRx = RegExp(
    r'(sign.?in|log.?in|log.?on|/auth\b|authoriz|войти|вход|авториз)',
    caseSensitive: false,
  );

  void _trackWebPage(String url) {
    final Uri? uri = Uri.tryParse(url);
    Insight.screenName(
      'web:${uri == null ? url : '${uri.host}${uri.path}'}',
    );
    Insight.event('web_page');
    Insight.tag('web_last_url', url);
    if (!_offerReached && !_pageHadError) {
      _offerReached = true;
      Insight.event('web_offer_reached');
      Insight.tag('offer_reached', 'true');
      if (uri?.host != null) Insight.tag('offer_host', uri!.host);
    }
    if (_depositRx.hasMatch(url)) {
      Insight.event('web_cashier_page');
      Insight.tag('reached_cashier', 'true');
    }
    _trackAuthPage(url);
  }

  void _trackAuthPage(String url) {
    if (_registerRx.hasMatch(url)) {
      Insight.event('web_register_page');
      Insight.tag('reached_register', 'true');
    } else if (_loginRx.hasMatch(url)) {
      Insight.event('web_login_page');
      Insight.tag('reached_login', 'true');
    }
  }

  static String _classifyWebError(WebResourceError err) {
    final String d = err.description.toLowerCase();
    final int c = err.errorCode;
    if (d.contains('connection_refused') ||
        d.contains('connection refused')) {
      return 'connection_refused';
    }
    if (d.contains('too_many_redirects') ||
        d.contains('too many redirects')) {
      return 'redirect_loop';
    }
    if (d.contains('name_not_resolved') ||
        d.contains('address_unreachable') ||
        d.contains('unknownhost') ||
        c == -2) {
      return 'dns_unresolved';
    }
    if (d.contains('timed out') || d.contains('timeout') || c == -8) {
      return 'timeout';
    }
    if (d.contains('internet_disconnected') ||
        d.contains('network_changed') ||
        c == -6) {
      return 'no_network';
    }
    if (d.contains('connection_reset')) return 'connection_reset';
    if (d.contains('connection_closed') || d.contains('empty_response')) {
      return 'connection_closed';
    }
    if (d.contains('ssl') || d.contains('cert') || c == -11) {
      return 'ssl_error';
    }
    if (d.contains('blocked')) return 'blocked';
    return 'other';
  }

  // In-page probe: the WebView DOM is invisible to Clarity replay.
  // We bridge SPA route changes, deposit/register/login clicks, and
  // auth form submits over the AegisInsight JS channel. Idempotent —
  // the `window.__aegisInsight` guard makes reinjection on every
  // navigation safe.
  void _installInsightProbe() {
    _web.runJavaScript(r'''
(function(){
  if (window.__aegisInsight) return; window.__aegisInsight = true;
  function send(t){ try { AegisInsight.postMessage(t); } catch(e){} }
  var DEP=/(deposit|cashier|top.?up|add funds|replenish|payment|pay now|checkout|withdraw|пополн|депозит|касс|оплат|внести|вывод|платеж)/i;
  var REG=/(sign.?up|regist|create.?account|регистрац|зарегистр)/i;
  var LOG=/(sign.?in|log.?in|log.?on|войти|вход|авториз)/i;
  var lastPath='';
  function reportPath(){ var p=location.pathname+location.search; if(p!==lastPath){ lastPath=p; send('path:'+p);} }
  reportPath();
  ['pushState','replaceState'].forEach(function(fn){ var o=history[fn]; history[fn]=function(){ var r=o.apply(this,arguments); setTimeout(reportPath,60); return r; }; });
  window.addEventListener('popstate',function(){ setTimeout(reportPath,60); });
  document.addEventListener('click',function(e){
    try{ var el=e.target;
      for(var i=0;i<4&&el;i++){
        var t=((el.innerText||el.value||(el.getAttribute&&el.getAttribute('aria-label'))||'')+'').trim();
        if(t){ if(DEP.test(t)){send('deposit_click:'+t.slice(0,60));return;}
               if(REG.test(t)){send('register_click:'+t.slice(0,60));return;}
               if(LOG.test(t)){send('login_click:'+t.slice(0,60));return;} }
        el=el.parentElement;
      }
    }catch(x){}
  },true);
  document.addEventListener('submit',function(e){
    try{ var f=e.target;
      var pw=f.querySelectorAll?f.querySelectorAll('input[type="password"]'):[];
      var blob=((f.innerText||'')+' '+(f.getAttribute('action')||'')+' '+(f.className||''));
      var confirm=f.querySelector&&(f.querySelector('input[name*="confirm" i]')||f.querySelector('input[name*="repeat" i]'));
      if(pw&&pw.length>=2){send('auth_submit:register');return;}
      if(pw&&pw.length===1){ send('auth_submit:'+((confirm||REG.test(blob))?'register':'login')); return; }
      if(REG.test(blob)){send('auth_submit:register');return;}
      if(LOG.test(blob)){send('auth_submit:login');return;}
      send('form_submit');
    }catch(x){ send('form_submit'); }
  },true);
})();
''');
  }

  void _onWebSignal(String raw) {
    final int i = raw.indexOf(':');
    final String type = i < 0 ? raw : raw.substring(0, i);
    final String data = i < 0 ? '' : raw.substring(i + 1);
    switch (type) {
      case 'path':
        Insight.event('web_spa_route');
        Insight.tag('web_last_path', data);
        if (_depositRx.hasMatch(data)) {
          Insight.event('web_cashier_page');
          Insight.tag('reached_cashier', 'true');
        }
        _trackAuthPage(data);
        break;
      case 'deposit_click':
        Insight.event('web_deposit_click');
        Insight.tag('deposit_intent', 'true');
        if (data.isNotEmpty) Insight.tag('deposit_label', data);
        break;
      case 'register_click':
        Insight.event('web_register_click');
        Insight.tag('register_intent', 'true');
        break;
      case 'login_click':
        Insight.event('web_login_click');
        Insight.tag('login_intent', 'true');
        break;
      case 'auth_submit':
        if (data == 'register') {
          Insight.event('web_register_submit');
          Insight.tag('attempted_register', 'true');
        } else {
          Insight.event('web_login_submit');
          Insight.tag('attempted_login', 'true');
        }
        break;
      case 'form_submit':
        Insight.event('web_form_submit');
        break;
    }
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
