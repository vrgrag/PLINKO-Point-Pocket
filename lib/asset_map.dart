// ============================================================
// AssetMap — centralised asset paths
// ============================================================
// Every image path used by the shell + the loading pipeline goes
// through a constant here. The game module keeps its own asset
// references — Point Pocket's game code was written before the gray
// part was added, so we do not disturb it.
//
// FINGERPRINT NOTE
// ---------------
// Two apps sharing the same folder layout or asset filenames are
// clustered by store scanners. Point Pocket keeps its screens at the
// project root ("assets/*.webp") — different from the template's
// nested "assets/<addon>/" pattern.  Do not consolidate later.
// ============================================================

class AssetMap {
  AssetMap._();

  // Loading screen artwork (portrait + landscape).
  static const String loadingPortrait = 'assets/Vertical_Loading_Screen.webp';
  static const String loadingLandscape =
      'assets/Horizontal_Loading_Screen.webp';

  // No-signal screen artwork.
  static const String noSignalPortrait = 'assets/Vertical_Nowifi_Screen.webp';
  static const String noSignalLandscape =
      'assets/Horizontal_Nowifi_Screen.webp';

  // Notification-permission promo artwork.
  static const String notificationsPortrait =
      'assets/Vertical_Notifications_Screen.webp';
  static const String notificationsLandscape =
      'assets/Horizontal_Notifications_Screen.webp';

  // Game backgrounds and hero art — used by the native part but
  // precached from the loading screen for a smooth handoff.
  static const String gameBg = 'assets/bg1_asset.webp';
  static const String gameName = 'assets/Game_Name.webp';

  // Ball art referenced by the game module (kept here so we can
  // precache everything the game will show in the first frame).
  static const List<String> ballArt = <String>[
    'assets/cyan_glass_sphere_asset.webp',
    'assets/blue_glass_sphere_asset.webp',
    'assets/green_glass_sphere_asset.webp',
    'assets/yellow_glass_sphere_asset.webp',
    'assets/orange_glass_sphere_asset.webp',
    'assets/purple_glass_sphere_asset.webp',
    'assets/magenta_glass_sphere_asset.webp',
    'assets/red_glass_sphere_asset.webp',
    'assets/turquoise_glass_sphere_asset.webp',
    'assets/glass_sorting_tube_asset.webp',
  ];

  /// Full list precached before we hand off to `HomeScreen`.
  static const List<String> precacheOnBoot = <String>[
    gameBg,
    gameName,
    ...ballArt,
  ];
}
