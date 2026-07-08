/// Which experience the Point Pocket shell has locked onto for this
/// install. Persisted in [PocketLedger] via the string returned by
/// [encode].
///
/// - [portal] → returning user previously routed to the WebView.
/// - [game]   → returning user previously routed to the native game.
/// - [unbound] → first launch, decision not yet made.
enum LaunchLane {
  portal,
  game,
  unbound;

  static LaunchLane parse(String? raw) {
    switch (raw) {
      case 'portal':
        return LaunchLane.portal;
      case 'game':
        return LaunchLane.game;
      default:
        return LaunchLane.unbound;
    }
  }

  String encode() => name;
}
