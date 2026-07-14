import 'package:flutter/material.dart';

import '../asset_map.dart';
import '../bridge/insight.dart';
import '../data/pocket_ledger.dart';
import '../gateway/coin_button.dart';
import '../relay/alert_relay.dart';
import '../relay/pulse_sensor.dart';
import '../vault_core/pocket_profile.dart';
import 'portal_screen.dart';

/// Push opt-in promo shown once before the WebView (gray mode).
/// Buttons are labeled "Accept" and "Skip" per TZ.  Skip arms a
/// 3-day cooldown before we may prompt again.  Accept fires the OS
/// permission dialog; a Deny sets the ledger's "OS banned" flag so
/// the invite never reappears (per the pitfalls invariant).
class AlertPromoScreen extends StatefulWidget {
  const AlertPromoScreen({
    super.key,
    required this.ledger,
    required this.alerts,
    required this.pulse,
    required this.target,
  });

  final PocketLedger ledger;
  final AlertRelay alerts;
  final PulseSensor pulse;
  final String target;

  @override
  State<AlertPromoScreen> createState() => _AlertPromoScreenState();
}

class _AlertPromoScreenState extends State<AlertPromoScreen> {
  @override
  void initState() {
    super.initState();
    Insight.screen('push_invite');
  }

  Future<void> _accept(BuildContext context) async {
    Insight.event('push_invite_accept');
    final bool granted = await widget.alerts.requestGrant();
    Insight.tag('notif_permission', granted ? 'granted' : 'denied');
    Insight.event(granted ? 'push_granted' : 'push_denied');
    if (!granted) {
      await widget.ledger.writeInviteWait(_cooldownExpiry());
    }
    if (context.mounted) _proceed(context);
  }

  Future<void> _skip(BuildContext context) async {
    Insight.event('push_invite_skip');
    Insight.tag('notif_permission', 'skipped');
    await widget.ledger.writeInviteWait(_cooldownExpiry());
    if (context.mounted) _proceed(context);
  }

  int _cooldownExpiry() =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 +
      PocketProfile.pushInviteCooldownSeconds;

  void _proceed(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => PortalScreen(
          target: widget.target,
          ledger: widget.ledger,
          alerts: widget.alerts,
          pulse: widget.pulse,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final bool landscape = mq.orientation == Orientation.landscape;
    final Size size = mq.size;
    final String bg = landscape
        ? AssetMap.notificationsLandscape
        : AssetMap.notificationsPortrait;

    final double acceptWidth = landscape
        ? (size.width * 0.32).clamp(220.0, 420.0)
        : (size.width * 0.72).clamp(220.0, 420.0);
    final double skipWidth = landscape
        ? (size.width * 0.24).clamp(160.0, 340.0)
        : (size.width * 0.55).clamp(180.0, 340.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0420),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(bg, fit: BoxFit.contain, alignment: Alignment.center),
          Positioned(
            left: 0,
            right: 0,
            bottom: landscape ? size.height * 0.08 : size.height * 0.09,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: acceptWidth,
                  child: CoinButton(
                    label: 'Accept',
                    compact: landscape,
                    onTap: () => _accept(context),
                  ),
                ),
                SizedBox(height: landscape ? 10 : 14),
                SizedBox(
                  width: skipWidth,
                  child: CoinGhostButton(
                    label: 'Skip',
                    compact: landscape,
                    onTap: () => _skip(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
