import 'package:flutter/material.dart';

import 'data/pocket_ledger.dart';
import 'gateway/entry_gate.dart';
import 'relay/alert_relay.dart';
import 'relay/pulse_sensor.dart';
import 'relay/signal_dispatch.dart';
import 'relay/trace_relay.dart';
import 'vault_core/pocket_profile.dart';

/// Root widget for Point Pocket. Owns the long-lived relays and
/// hands them to the entry gate.
///
/// The MaterialApp title is sourced from `PocketProfile.humanName` so
/// it stays in sync with the store listing and the Android
/// `android:label`. Do not hard-code it here.
class PocketRoot extends StatelessWidget {
  const PocketRoot({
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
  Widget build(BuildContext context) {
    return MaterialApp(
      title: PocketProfile.humanName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFFAA1D),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0A0420),
      ),
      home: EntryGate(
        ledger: ledger,
        pulse: pulse,
        trace: trace,
        dispatch: dispatch,
        alerts: alerts,
      ),
    );
  }
}
