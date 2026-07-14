import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../asset_map.dart';
import '../bridge/insight.dart';
import '../data/launch_lane.dart';
import '../data/pocket_ledger.dart';
import '../data/signal_report.dart';
import '../portal/alert_promo_screen.dart';
import '../portal/no_signal_screen.dart';
import '../portal/portal_screen.dart';
import '../relay/alert_relay.dart';
import '../relay/pulse_sensor.dart';
import '../relay/signal_dispatch.dart';
import '../relay/trace_relay.dart';
import '../screens/home_screen.dart';
import '../vault_core/pocket_profile.dart';

// ============================================================
// ENTRY GATE — loading + gray/white routing decision engine
// ============================================================
// The single startup screen. Shows the loading artwork with an animated
// caption + progress bar while it resolves attribution and queries the
// config gate, then routes to either the WebView (gray) or the native
// Point Pocket game (white).
//
// FIRST-LAUNCH UX INVARIANT
// -------------------------
// If the device is offline on the very first launch (OneLink install
// with Wi-Fi disabled), `_firstBoot()` short-circuits into
// `_toNoSignal()` BEFORE the AppsFlyer SDK is awaited. The user sees
// the No-Signal screen on frame 1; Retry restarts the full pipeline
// via `Navigator.pushReplacement` back into this widget.
//
// WHITE-PART OFFLINE INVARIANT
// ----------------------------
// If the ledger already carries `LaunchLane.game` (returning offline-
// classified user), we go STRAIGHT to the game — no connectivity
// check, no gate call. The game module needs no network to run.
// ============================================================

class EntryGate extends StatefulWidget {
  const EntryGate({
    super.key,
    required this.ledger,
    required this.pulse,
    required this.trace,
    required this.dispatch,
    required this.alerts,
  });

  final PocketLedger ledger;
  final PulseSensor pulse;
  final TraceRelay trace;
  final SignalDispatch dispatch;
  final AlertRelay alerts;

  @override
  State<EntryGate> createState() => _EntryGateState();
}

class _EntryGateState extends State<EntryGate>
    with SingleTickerProviderStateMixin {
  double _progress = 0.04;
  bool _handedOff = false;
  Ticker? _clock;
  Duration _elapsed = Duration.zero;
  bool _pipelineDone = false;
  int _dotFrame = 0;
  Timer? _dotTimer;

  // Estimated boot budget until the fetch completes; the bar eases
  // toward 0.90 across this window.  See §"Loading bar animation
  // — timing contract" in the guide.
  static const Duration _budget = Duration(milliseconds: 4200);

  @override
  void initState() {
    super.initState();
    Insight.screen('loading');
    widget.alerts.onTokenRotated = _repostOnTokenRefresh;
    _clock = createTicker(_onTick)..start();
    _dotTimer = Timer.periodic(const Duration(milliseconds: 420), (_) {
      if (!mounted) return;
      setState(() => _dotFrame = (_dotFrame + 1) % 4);
    });
    _drive();
  }

  @override
  void dispose() {
    widget.alerts.onTokenRotated = null;
    _clock?.dispose();
    _dotTimer?.cancel();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    if (_handedOff) return;

    // Two-phase driver.  Until the pipeline reports done, ease toward
    // 0.90 across the budget.  When done, snap to 1.0 across 250ms.
    final double phase =
        (_elapsed.inMilliseconds / _budget.inMilliseconds).clamp(0.0, 1.0);
    final double eased = Curves.easeOutCubic.transform(phase);
    final double capped = _pipelineDone ? 1.0 : (eased * 0.90).clamp(0.04, 0.9);
    if ((capped - _progress).abs() > 0.001) {
      setState(() => _progress = capped);
    }
  }

  Future<void> _drive() async {
    await widget.alerts.launch();

    switch (widget.ledger.readLane()) {
      case LaunchLane.game:
        // Returning offline-classified user — game works without
        // network; skip the connectivity check and the gate call.
        await _toGame();
        break;
      case LaunchLane.portal:
        await _returningPortal();
        break;
      case LaunchLane.unbound:
        await _firstBoot();
        break;
    }
  }

  Future<void> _firstBoot() async {
    if (!await widget.pulse.isReachable()) {
      _toNoSignal();
      return;
    }

    await widget.trace.kindle();
    await Future.wait<void>(<Future<void>>[
      widget.trace.awaitInstall(
        seconds: PocketProfile.firstLaunchAttributionSeconds,
      ),
      widget.trace.awaitDeepLink(),
    ]);

    final SignalReport report = await _ask();
    if (report.ok && report.hasTarget) {
      await widget.ledger.writeLane(LaunchLane.portal);
      await _finalise();
      _toPortal(report.target!);
    } else {
      await widget.ledger.writeLane(LaunchLane.game);
      await _toGame();
    }
  }

  Future<void> _returningPortal() async {
    if (!await widget.pulse.isReachable()) {
      _toNoSignal();
      return;
    }

    // Pending push link wins over everything else.
    final String? pending = await widget.ledger.drainPendingLink();
    if (pending != null) {
      Insight.event('route_push_link');
      await _finalise();
      _toPortal(pending);
      return;
    }

    final String? cached = await widget.ledger.readCachedTarget();

    await widget.trace.kindle();
    await Future.wait<void>(<Future<void>>[
      widget.trace.awaitInstall(
        seconds: PocketProfile.returningAttributionSeconds,
      ),
      widget.trace.awaitDeepLink(),
    ]);

    final SignalReport report = await _ask();
    await _finalise();

    if (report.ok && report.hasTarget) {
      _toPortal(report.target!);
    } else if (cached != null && cached.isNotEmpty) {
      Insight.event('route_cached_link');
      _toPortal(cached);
    } else {
      _toNoSignal();
    }
  }

  Future<SignalReport> _ask() async {
    final String locale = Platform.localeName.replaceAll('-', '_');
    final Map<String, dynamic> body = await widget.trace.assembleBody(
      locale: locale,
      pushToken: widget.alerts.token,
    );
    // Post-attribution identify: aid is only known once assembleBody
    // has folded in the AppsFlyer device uid. This groups every
    // subsequent event under the acquired user (see rule §2).
    Insight.identify(
      body['af_id']?.toString(),
      tags: <String, String>{
        'af_status': body['af_status']?.toString() ?? '',
        'media_source': body['media_source']?.toString() ?? '',
        'campaign': body['campaign']?.toString() ?? '',
        'os': body['os']?.toString() ?? '',
        'locale': body['locale']?.toString() ?? '',
      },
    );
    return widget.dispatch.query(body);
  }

  Future<void> _repostOnTokenRefresh(String token) async {
    final String locale = Platform.localeName.replaceAll('-', '_');
    final Map<String, dynamic> body = await widget.trace.assembleBody(
      locale: locale,
      pushToken: token,
    );
    widget.dispatch.query(body);
  }

  Future<void> _finalise() async {
    if (!mounted) return;
    setState(() => _pipelineDone = true);
    // Give the bar time to reach 1.0 visibly.
    await Future<void>.delayed(const Duration(milliseconds: 260));
  }

  // ─── Routes ───

  Future<void> _toGame() async {
    Insight.tag('run_mode', 'native');
    Insight.event('route_native');
    // Game is portrait-only — lock orientation now.
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
      overlays: <SystemUiOverlay>[],
    );
    // Precache game art for a smooth handoff.
    await _warmGameArt();
    await _finalise();
    if (_handedOff || !mounted) return;
    _handedOff = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (BuildContext c, Animation<double> a, Animation<double> b) =>
            const HomeScreen(),
        transitionsBuilder: (BuildContext c, Animation<double> a,
                Animation<double> b, Widget child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _warmGameArt() async {
    for (final String path in AssetMap.precacheOnBoot) {
      if (!mounted) return;
      try {
        // ignore: use_build_context_synchronously
        await precacheImage(AssetImage(path), context);
      } catch (_) {}
    }
  }

  void _toPortal(String link) {
    if (_handedOff || !mounted) return;
    _handedOff = true;
    Insight.tag('run_mode', 'web');
    Insight.event('route_web');
    if (widget.ledger.shouldOfferPushInvite()) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AlertPromoScreen(
            ledger: widget.ledger,
            alerts: widget.alerts,
            pulse: widget.pulse,
            target: link,
          ),
        ),
      );
    } else {
      // Returning user skips the invite — classify the notif state so
      // `notif_permission` is never blank in the dashboard.
      Insight.tag(
        'notif_permission',
        widget.ledger.isPushGranted()
            ? 'granted'
            : widget.ledger.isPushOsBanned()
                ? 'os_denied'
                : 'snoozed',
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PortalScreen(
            target: link,
            ledger: widget.ledger,
            alerts: widget.alerts,
            pulse: widget.pulse,
          ),
        ),
      );
    }
  }

  void _toNoSignal() {
    if (_handedOff || !mounted) return;
    _handedOff = true;
    Insight.event('route_offline');
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NoSignalScreen(
          onRetry: (_) => EntryGate(
            ledger: widget.ledger,
            pulse: widget.pulse,
            trace: widget.trace,
            dispatch: widget.dispatch,
            alerts: widget.alerts,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0420),
      body: PopScope(
        canPop: false,
        child: OrientationBuilder(
          builder: (BuildContext context, Orientation orientation) {
            final bool landscape = orientation == Orientation.landscape;
            final String bg = landscape
                ? AssetMap.loadingLandscape
                : AssetMap.loadingPortrait;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Image.asset(bg, fit: BoxFit.cover),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.transparent,
                        Color(0x99000000),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      landscape ? 96 : 32,
                      0,
                      landscape ? 96 : 32,
                      landscape ? 24 : 42,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _CaptionBanner(dotFrame: _dotFrame),
                        const SizedBox(height: 14),
                        _CoinTrack(progress: _progress),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CaptionBanner extends StatelessWidget {
  const _CaptionBanner({required this.dotFrame});

  final int dotFrame;

  @override
  Widget build(BuildContext context) {
    final String dots = '.' * dotFrame;
    return Text(
      'Loading$dots',
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 22,
        height: 1.0,
        fontWeight: FontWeight.w800,
        color: Colors.white,
        letterSpacing: 2.0,
        shadows: <Shadow>[
          Shadow(color: Color(0xFFFFAA1D), blurRadius: 18),
          Shadow(color: Color(0x66000000), offset: Offset(0, 2), blurRadius: 4),
        ],
      ),
    );
  }
}

class _CoinTrack extends StatelessWidget {
  const _CoinTrack({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        return Container(
          height: 20,
          decoration: BoxDecoration(
            color: const Color(0x66000000),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFFFDC72).withValues(alpha: 0.8),
              width: 2,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x55FF8A00),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Color(0xFFFFDC72),
                        Color(0xFFFFAA1D),
                        Color(0xFFE07B00),
                      ],
                      stops: <double>[0.0, 0.55, 1.0],
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Color(0xFFFFAA1D),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
