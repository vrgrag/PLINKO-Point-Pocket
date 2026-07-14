import 'package:flutter/material.dart';

import '../bridge/insight.dart';
import '../game/game_config.dart';
import '../game/game_state.dart';
import '../services/game_storage.dart';
import '../widgets/tube_widget.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  GameState? _stateOrNull;
  int _level = 1;
  int _bestScore = 0;
  int _completed = 0;
  int _hintsGlobal = 0;
  int _selectedTube = -1;
  int? _hintFrom;
  int? _hintTo;
  DateTime? _startedAt;

  GameState get _state => _stateOrNull!;

  @override
  void initState() {
    super.initState();
    Insight.screen('game');
    _init();
  }

  Future<void> _init() async {
    final GameStorage storage = await GameStorage.instance();
    await storage.ensureDailyReset();
    if (!mounted) return;
    setState(() {
      _level = storage.currentLevel;
      _bestScore = storage.bestScore;
      _completed = storage.completedLevels;
      _hintsGlobal = storage.hintsUsed;
      _stateOrNull = GameState.generate(_level);
      _startedAt = DateTime.now();
    });
    Insight.tag('level', '$_level');
    Insight.event('game_level_start');
  }

  Future<void> _onTubeTap(int index) async {
    if (_hintFrom != null) {
      setState(() {
        _hintFrom = null;
        _hintTo = null;
      });
    }
    if (_selectedTube == -1) {
      if (_state.tubes[index].isEmpty) return;
      setState(() => _selectedTube = index);
      return;
    }
    if (_selectedTube == index) {
      setState(() => _selectedTube = -1);
      return;
    }
    if (_state.canMove(_selectedTube, index)) {
      setState(() {
        _state.applyMove(_selectedTube, index);
        _selectedTube = -1;
      });
      final GameStorage storage = await GameStorage.instance();
      await storage.addMoves(1);
      await storage.addDailyProgress('moves_200', 1);
      if (_state.isSolved) {
        await _onLevelSolved();
      }
    } else {
      // If new selection has ball, switch selection.
      if (_state.tubes[index].isNotEmpty) {
        setState(() => _selectedTube = index);
      } else {
        setState(() => _selectedTube = -1);
      }
    }
  }

  Future<void> _onLevelSolved() async {
    final GameStorage storage = await GameStorage.instance();
    final Duration elapsed = DateTime.now().difference(_startedAt ?? DateTime.now());
    final int seconds = elapsed.inSeconds;
    final int baseScore = 100 * _level;
    final int moveBonus = (150 - _state.moves).clamp(0, 150);
    final int timeBonus = (120 - seconds).clamp(0, 120);
    final int hintPenalty = _state.hintsUsed * 20;
    final int total = baseScore + moveBonus + timeBonus - hintPenalty;
    await storage.incrementCompleted();
    await storage.setCurrentLevel(_level + 1);

    // Update sorted balls (each ball placed correctly counts).
    final int sorted =
        _state.tubes.fold<int>(0, (int a, List<int> t) => a + t.length);
    await storage.addSorted(sorted);
    await storage.addDailyProgress('sort_500', sorted);
    await storage.addDailyProgress('levels_10', 1);
    if (_state.hintsUsed == 0) {
      await storage.addDailyProgress('no_hints', 1);
    }
    if (_state.hintsUsed == 0) {
      final int streak = storage.perfectStreak + 1;
      await storage.setPerfectStreak(streak);
      if (streak >= 5) {
        await storage.addDailyProgress('streak_5', 1);
      }
    } else {
      await storage.setPerfectStreak(0);
    }

    if (total > storage.bestScore) {
      await storage.setBestScore(total);
    }

    Insight.event('game_level_complete');
    Insight.tag('last_level_score', '$total');

    if (!mounted) return;
    _showLevelCompleteDialog(total, moveBonus, timeBonus, hintPenalty);
  }

  void _showLevelCompleteDialog(int total, int moveBonus, int timeBonus, int hintPenalty) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        return Dialog(
          backgroundColor: const Color(0xFF16092E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: Color(0xFF7A2BFF), width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'LEVEL COMPLETE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    shadows: <Shadow>[
                      Shadow(color: Color(0xFF00E5FF), blurRadius: 14),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    children: <Widget>[
                      _scoreRow('Base', 100 * _level),
                      _scoreRow('Move bonus', moveBonus),
                      _scoreRow('Time bonus', timeBonus),
                      if (hintPenalty > 0)
                        _scoreRow('Hint penalty', -hintPenalty),
                      const Divider(color: Colors.white24, height: 20),
                      _scoreRow('Score', total, big: true),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          Navigator.of(context).pop();
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white54),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text(
                          'HOME',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _init();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF2BD6),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'NEXT',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _scoreRow(String label, int v, {bool big = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: Colors.white70,
              fontSize: big ? 18 : 14,
              fontWeight: big ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          Text(
            '$v',
            style: TextStyle(
              color: big ? const Color(0xFFFFE300) : Colors.white,
              fontSize: big ? 22 : 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _undo() async {
    setState(() {
      _state.undo();
      _selectedTube = -1;
      _hintFrom = null;
      _hintTo = null;
    });
  }

  Future<void> _hint() async {
    final Move? m = _state.findHint();
    if (m == null) return;
    setState(() {
      _state.hintsUsed += 1;
      _hintFrom = m.from;
      _hintTo = m.to;
      _selectedTube = -1;
    });
    final GameStorage storage = await GameStorage.instance();
    await storage.incrementHintsUsed();
    setState(() {
      _hintsGlobal = storage.hintsUsed;
    });
  }

  Future<void> _restart() async {
    setState(() {
      _stateOrNull = GameState.generate(_level);
      _selectedTube = -1;
      _hintFrom = null;
      _hintTo = null;
      _startedAt = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_stateOrNull == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A0420),
        body: Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset('assets/bg2_asset.webp', fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.4)),
          SafeArea(
            child: Column(
              children: <Widget>[
                _TopBar(
                  level: _level,
                  moves: _state.moves,
                  bestScore: _bestScore,
                  completed: _completed,
                  hintsUsed: _hintsGlobal,
                  onBack: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Center(
                    child: LayoutBuilder(
                      builder: (BuildContext ctx, BoxConstraints c) {
                        return _buildBoard(c);
                      },
                    ),
                  ),
                ),
                _BottomActions(
                  onUndo: _undo,
                  onHint: _hint,
                  onRestart: _restart,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoard(BoxConstraints c) {
    final int count = _state.tubeCount;
    final int perRow = count <= 5 ? count : (count / 2).ceil();
    final int rows = (count / perRow).ceil();
    final double maxWidth = c.maxWidth - 24;
    final double maxHeight = c.maxHeight - 24;
    double tubeW = maxWidth / perRow - 10;
    double tubeH = maxHeight / rows - 16;
    // Maintain tube aspect ratio ~ 1:3 (width:height).
    if (tubeH > tubeW * 3.4) tubeH = tubeW * 3.4;
    if (tubeW > tubeH / 3.4) tubeW = tubeH / 3.4;

    final List<Widget> tubeWidgets = <Widget>[];
    for (int i = 0; i < count; i++) {
      tubeWidgets.add(
        SizedBox(
          width: tubeW,
          height: tubeH,
          child: TubeWidget(
            balls: _state.tubes[i],
            selected: _selectedTube == i,
            capacity: GameConfig.tubeCapacity,
            hintFrom: _hintFrom == i,
            hintTo: _hintTo == i,
            onTap: () => _onTubeTap(i),
          ),
        ),
      );
    }

    final List<Widget> rowsWidgets = <Widget>[];
    for (int r = 0; r < rows; r++) {
      final int start = r * perRow;
      final int end = (start + perRow).clamp(0, count);
      rowsWidgets.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            for (int i = start; i < end; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: tubeWidgets[i],
              ),
          ],
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (int i = 0; i < rowsWidgets.length; i++) ...<Widget>[
          rowsWidgets[i],
          if (i != rowsWidgets.length - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.level,
    required this.moves,
    required this.bestScore,
    required this.completed,
    required this.hintsUsed,
    required this.onBack,
  });

  final int level;
  final int moves;
  final int bestScore;
  final int completed;
  final int hintsUsed;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: onBack,
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              _pill('LEVEL $level', const Color(0xFF00E5FF)),
              const SizedBox(width: 8),
              _pill('MOVES $moves', const Color(0xFFFF2BD6)),
              const Spacer(),
              const SizedBox(width: 44),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _stat('Best', '$bestScore'),
              _stat('Solved', '$completed'),
              _stat('Hints', '$hintsUsed'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color glow) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.black.withValues(alpha: 0.45),
        border: Border.all(color: glow.withValues(alpha: 0.9), width: 1.5),
        boxShadow: <BoxShadow>[
          BoxShadow(color: glow.withValues(alpha: 0.55), blurRadius: 14),
        ],
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 13,
          letterSpacing: 1.3,
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.onUndo,
    required this.onHint,
    required this.onRestart,
  });

  final VoidCallback onUndo;
  final VoidCallback onHint;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          _actionButton(
            icon: Icons.undo_rounded,
            label: 'UNDO',
            color: const Color(0xFF00E5FF),
            onTap: onUndo,
          ),
          _actionButton(
            icon: Icons.lightbulb_outline_rounded,
            label: 'HINT',
            color: const Color(0xFFFFE300),
            onTap: onHint,
          ),
          _actionButton(
            icon: Icons.refresh_rounded,
            label: 'RESTART',
            color: const Color(0xFFFF2BD6),
            onTap: onRestart,
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.9), width: 1.5),
          boxShadow: <BoxShadow>[
            BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 14),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 11,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
