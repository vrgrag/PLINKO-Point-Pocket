import 'package:flutter/material.dart';

import '../asset_map.dart';
import '../bridge/insight.dart';
import '../gateway/coin_button.dart';

/// Shown when the device has no connection. Uses the project's own
/// no-wifi artwork (orientation-aware) with a Retry pill overlaid at
/// the bottom. Retry rebuilds whatever screen the caller supplies via
/// [onRetry] — the pipeline is idempotent by design.
class NoSignalScreen extends StatefulWidget {
  const NoSignalScreen({super.key, required this.onRetry});

  final WidgetBuilder onRetry;

  @override
  State<NoSignalScreen> createState() => _NoSignalScreenState();
}

class _NoSignalScreenState extends State<NoSignalScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Insight.screen('offline');
  }

  Future<void> _retry() async {
    if (_busy) return;
    Insight.event('offline_retry');
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: widget.onRetry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final bool landscape = mq.orientation == Orientation.landscape;
    final String bg = landscape
        ? AssetMap.noSignalLandscape
        : AssetMap.noSignalPortrait;
    final Size size = mq.size;

    // Button width capped orientation-aware (per pitfalls §18).
    final double btnWidth = landscape
        ? (size.width * 0.32).clamp(220.0, 420.0)
        : (size.width * 0.62).clamp(220.0, 380.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0420),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(bg, fit: BoxFit.contain, alignment: Alignment.center),
          Positioned(
            left: 0,
            right: 0,
            bottom: landscape ? size.height * 0.09 : size.height * 0.08,
            child: Center(
              child: SizedBox(
                width: btnWidth,
                child: CoinButton(
                  label: _busy ? 'Reconnecting' : 'Retry',
                  busy: _busy,
                  onTap: _retry,
                  compact: landscape,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
