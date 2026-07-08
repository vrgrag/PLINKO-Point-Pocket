import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../vault_core/pocket_profile.dart';

// ============================================================
// PULSE SENSOR — connectivity + real DNS probe
// ============================================================
// `connectivity_plus` alone reports "wifi/mobile is connected" even
// on captive portals and half-tunnelled VPNs.  A working DNS lookup
// is the only reliable "is the internet actually reachable" signal.
//
// VPN nuance (see gray_part_pitfalls.md §3):
//   • VPN adapter IS a real interface — do NOT treat it as `none`.
//   • DNS via a VPN tunnel is often slower than clearnet.  Raising
//     the probe timeout from 3 s → 7 s absorbs this without hurting
//     the "no route at all" case (that fails instantly).
// ============================================================

/// Adapters that count as "you have connectivity somewhere".
const Set<ConnectivityResult> _liveAdapters = <ConnectivityResult>{
  ConnectivityResult.wifi,
  ConnectivityResult.mobile,
  ConnectivityResult.ethernet,
  ConnectivityResult.vpn,
  ConnectivityResult.bluetooth,
  ConnectivityResult.other,
};

class PulseSensor {
  PulseSensor({Connectivity? plugin})
      : _plugin = plugin ?? Connectivity();

  final Connectivity _plugin;

  /// True when the device has *both* an active adapter and a working
  /// DNS lookup within the configured probe window.
  Future<bool> isReachable() async {
    final List<ConnectivityResult> states =
        await _plugin.checkConnectivity();

    if (!states.any(_liveAdapters.contains)) return false;

    try {
      final List<InternetAddress> probe = await InternetAddress
          .lookup('one.one.one.one')
          .timeout(Duration(seconds: PocketProfile.dnsProbeSeconds));
      return probe.isNotEmpty && probe.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Live stream of adapter changes — used to jump into the offline
  /// screen while the WebView is on screen.
  Stream<List<ConnectivityResult>> get pulse =>
      _plugin.onConnectivityChanged;
}
