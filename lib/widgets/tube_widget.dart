import 'package:flutter/material.dart';

import '../game/game_config.dart';

class TubeWidget extends StatelessWidget {
  const TubeWidget({
    super.key,
    required this.balls,
    required this.selected,
    required this.capacity,
    required this.onTap,
    this.hintFrom = false,
    this.hintTo = false,
  });

  final List<int> balls;
  final bool selected;
  final int capacity;
  final bool hintFrom;
  final bool hintTo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double width = c.maxWidth;
        final double height = c.maxHeight;
        final double bottomPadding = height * 0.06;
        final double topPadding = height * 0.06;
        final double innerHeight = height - bottomPadding - topPadding;
        const double ballGap = 2.0;
        double ballSize = width * 0.80;
        final double maxBySlot = (innerHeight - (capacity - 1) * ballGap) / capacity;
        if (ballSize > maxBySlot) ballSize = maxBySlot;
        final double totalBallsHeight =
            capacity * ballSize + (capacity - 1) * ballGap;

        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            transform: selected
                ? (Matrix4.identity()..translateByDouble(0.0, -10.0, 0.0, 1.0))
                : Matrix4.identity(),
            decoration: BoxDecoration(
              boxShadow: <BoxShadow>[
                if (selected)
                  const BoxShadow(
                    color: Color(0xFF00E5FF),
                    blurRadius: 22,
                    spreadRadius: 2,
                  ),
                if (hintFrom)
                  const BoxShadow(
                    color: Color(0xFFFFE300),
                    blurRadius: 22,
                    spreadRadius: 2,
                  ),
                if (hintTo)
                  const BoxShadow(
                    color: Color(0xFF3EFF7A),
                    blurRadius: 22,
                    spreadRadius: 2,
                  ),
              ],
            ),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: <Widget>[
                Positioned.fill(
                  child: Image.asset(
                    'assets/glass_sorting_tube_asset.webp',
                    fit: BoxFit.fill,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(
                    bottom: bottomPadding,
                    top: topPadding,
                  ),
                  child: SizedBox(
                    width: width,
                    height: totalBallsHeight,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: <Widget>[
                        for (int i = 0; i < balls.length; i++)
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 220),
                            bottom: i * (ballSize + ballGap),
                            child: _Ball(
                              colorId: balls[i],
                              size: ballSize,
                              lifted:
                                  selected && i == balls.length - 1,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Ball extends StatelessWidget {
  const _Ball({
    required this.colorId,
    required this.size,
    required this.lifted,
  });

  final int colorId;
  final double size;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final BallColorSpec spec = GameConfig.allColors[colorId];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      transform: lifted
          ? (Matrix4.identity()..translateByDouble(0.0, -6.0, 0.0, 1.0))
          : Matrix4.identity(),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: spec.glow.withValues(alpha: 0.75),
            blurRadius: 14,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Image.asset(spec.asset, fit: BoxFit.contain),
    );
  }
}
