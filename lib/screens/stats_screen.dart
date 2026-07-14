import 'package:flutter/material.dart';

import '../bridge/insight.dart';
import '../services/game_storage.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  GameStorage? _storage;

  @override
  void initState() {
    super.initState();
    Insight.screen('stats');
    _load();
  }

  Future<void> _load() async {
    final GameStorage s = await GameStorage.instance();
    if (!mounted) return;
    setState(() => _storage = s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset('assets/bg3_asset.webp', fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.5)),
          SafeArea(
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded,
                          color: Colors.white),
                    ),
                    const Expanded(
                      child: Text(
                        'STATISTICS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          shadows: <Shadow>[
                            Shadow(color: Color(0xFF00E5FF), blurRadius: 14),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                Expanded(
                  child: _storage == null
                      ? const Center(
                          child: CircularProgressIndicator(
                              color: Colors.white),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(20),
                          child: GridView.count(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 1.2,
                            children: <Widget>[
                              _StatBox(
                                label: 'Current level',
                                value: '${_storage!.currentLevel}',
                                icon: Icons.stairs_rounded,
                                color: const Color(0xFF00E5FF),
                              ),
                              _StatBox(
                                label: 'Completed levels',
                                value: '${_storage!.completedLevels}',
                                icon: Icons.check_circle_outline_rounded,
                                color: const Color(0xFF3EFF7A),
                              ),
                              _StatBox(
                                label: 'Best score',
                                value: '${_storage!.bestScore}',
                                icon: Icons.emoji_events_rounded,
                                color: const Color(0xFFFFE300),
                              ),
                              _StatBox(
                                label: 'Total moves',
                                value: '${_storage!.totalMoves}',
                                icon: Icons.swap_horiz_rounded,
                                color: const Color(0xFFFF2BD6),
                              ),
                              _StatBox(
                                label: 'Balls sorted',
                                value: '${_storage!.totalSorted}',
                                icon: Icons.blur_circular_rounded,
                                color: const Color(0xFF7A2BFF),
                              ),
                              _StatBox(
                                label: 'Hints used',
                                value: '${_storage!.hintsUsed}',
                                icon: Icons.tips_and_updates_outlined,
                                color: const Color(0xFFFF8A00),
                              ),
                            ],
                          ),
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

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: color.withValues(alpha: 0.7), width: 1.4),
        boxShadow: <BoxShadow>[
          BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 18),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Icon(icon, color: color, size: 28),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
