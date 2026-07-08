import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/pocket_ledger.dart';
import '../data/signal_report.dart';
import '../vault_core/pocket_profile.dart';
import 'masked_agent.dart';

// ============================================================
// SIGNAL DISPATCH — config-gate POST + cached URL bookkeeping
// ============================================================
// Sends the merged attribution body to the config endpoint and folds
// the reply into a `SignalReport`. On a positive answer the content
// link + ttl are stored in the ledger so returning launches can fall
// back to the last-known-good if the network later drops out.
//
// Empty endpoint (no manager credentials yet) short-circuits to a
// miss, routing the user to the native game.
// ============================================================

class SignalDispatch {
  SignalDispatch(this._ledger);

  final PocketLedger _ledger;

  Future<SignalReport> query(Map<String, dynamic> body) async {
    final String endpoint = PocketProfile.gateUrl;
    if (endpoint.isEmpty) {
      return SignalReport.miss('gate-empty');
    }

    try {
      final http.Response res = await maskedAgent
          .post(
            Uri.parse(endpoint),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(Duration(seconds: PocketProfile.gateTimeoutSeconds));

      if (res.statusCode != 200) {
        return SignalReport.miss('http-${res.statusCode}');
      }

      final SignalReport report = SignalReport.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>,
      );

      if (report.ok && report.hasTarget) {
        await _ledger.writeCachedTarget(report.target!);
        if (report.expiresAt != null) {
          await _ledger.writeTargetTtl(report.expiresAt!);
        }
      }
      return report;
    } catch (e) {
      return SignalReport.miss(e.toString());
    }
  }

  Future<String?> cachedTarget() => _ledger.readCachedTarget();
}
