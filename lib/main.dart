import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bridge/insight.dart';
import 'data/pocket_ledger.dart';
import 'pocket_app.dart';
import 'relay/alert_relay.dart';
import 'relay/masked_agent.dart';
import 'relay/pulse_sensor.dart';
import 'relay/signal_dispatch.dart';
import 'relay/trace_relay.dart';

// ============================================================
// main.dart — Point Pocket bootstrap
// ============================================================
// Wiring order (do NOT reshuffle without reading android_gray_guide):
//
//   1. WidgetsFlutterBinding — required before any plugin call.
//   2. Firebase + App Check — best-effort; failures must NEVER block
//      startup (the config gate then falls back to the native game).
//   3. Orientation whitelist — the loading + WebView screens rotate
//      freely; the game re-locks to portrait inside EntryGate._toGame.
//   4. Status bar transparent + light icons — loading artwork is
//      full-bleed.
//   5. maskedAgent.prime() — assembles the forged device UA used by
//      BOTH the config HTTP client and the WebView. Do this BEFORE
//      any relay is built.
//   6. PocketLedger.warmUp() — reads SharedPreferences into memory so
//      the very first frame of EntryGate can decide the route
//      synchronously (no async await = no white flash).
//   7. Relays are constructed but not `launch()`-ed here — the alert
//      relay is booted from inside EntryGate once the UI is up.
// ============================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase + App Check are optional until credentials land; failures
  // must not block startup.
  try {
    await Firebase.initializeApp();
    await FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
    );
  } catch (_) {}

  await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // Forge the User-Agent BEFORE any relay is instantiated — the signal
  // dispatch will use maskedAgent.userAgent on its first HTTP call.
  await maskedAgent.prime();

  final PocketLedger ledger = PocketLedger();
  await ledger.warmUp();

  final PulseSensor pulse = PulseSensor();
  final TraceRelay trace = TraceRelay();
  final SignalDispatch dispatch = SignalDispatch(ledger);
  final AlertRelay alerts = AlertRelay(ledger);

  runApp(ClarityWidget(
    clarityConfig: Insight.config,
    app: PocketRoot(
      ledger: ledger,
      pulse: pulse,
      trace: trace,
      dispatch: dispatch,
      alerts: alerts,
    ),
  ));
}
