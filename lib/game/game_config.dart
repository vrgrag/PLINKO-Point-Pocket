import 'package:flutter/material.dart';

class BallColorSpec {
  const BallColorSpec({
    required this.id,
    required this.asset,
    required this.glow,
    required this.name,
  });

  final int id;
  final String asset;
  final Color glow;
  final String name;
}

class GameConfig {
  static const List<BallColorSpec> allColors = <BallColorSpec>[
    BallColorSpec(
      id: 0,
      asset: 'assets/cyan_glass_sphere_asset.webp',
      glow: Color(0xFF00E5FF),
      name: 'Cyan',
    ),
    BallColorSpec(
      id: 1,
      asset: 'assets/blue_glass_sphere_asset.webp',
      glow: Color(0xFF2B7CFF),
      name: 'Blue',
    ),
    BallColorSpec(
      id: 2,
      asset: 'assets/green_glass_sphere_asset.webp',
      glow: Color(0xFF3EFF7A),
      name: 'Lime',
    ),
    BallColorSpec(
      id: 3,
      asset: 'assets/yellow_glass_sphere_asset.webp',
      glow: Color(0xFFFFE300),
      name: 'Yellow',
    ),
    BallColorSpec(
      id: 4,
      asset: 'assets/orange_glass_sphere_asset.webp',
      glow: Color(0xFFFF8A00),
      name: 'Orange',
    ),
    BallColorSpec(
      id: 5,
      asset: 'assets/purple_glass_sphere_asset.webp',
      glow: Color(0xFF9B2BFF),
      name: 'Purple',
    ),
    BallColorSpec(
      id: 6,
      asset: 'assets/magenta_glass_sphere_asset.webp',
      glow: Color(0xFFFF3BCC),
      name: 'Pink',
    ),
    BallColorSpec(
      id: 7,
      asset: 'assets/red_glass_sphere_asset.webp',
      glow: Color(0xFFFF3B3B),
      name: 'Red',
    ),
    BallColorSpec(
      id: 8,
      asset: 'assets/turquoise_glass_sphere_asset.webp',
      glow: Color(0xFF00FFB4),
      name: 'Turquoise',
    ),
  ];

  /// Tube capacity (balls per tube).
  static const int tubeCapacity = 4;

  /// Determines the number of colors for a level (progressive difficulty).
  static int colorsForLevel(int level) {
    // Level 1: 3 colors, add one every 2 levels, cap at 9.
    final int c = 3 + ((level - 1) ~/ 2);
    return c.clamp(3, allColors.length);
  }

  /// Number of empty tubes for a level.
  static int emptyTubesForLevel(int level) {
    if (level <= 3) return 2;
    if (level <= 8) return 2;
    return 2;
  }
}
