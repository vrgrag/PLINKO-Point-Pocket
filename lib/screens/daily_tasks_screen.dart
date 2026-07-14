import 'package:flutter/material.dart';

import '../bridge/insight.dart';
import '../services/game_storage.dart';

class DailyTask {
  const DailyTask({
    required this.id,
    required this.title,
    required this.description,
    required this.goal,
    required this.reward,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final int goal;
  final int reward;
  final IconData icon;
}

const List<DailyTask> _tasks = <DailyTask>[
  DailyTask(
    id: 'levels_10',
    title: 'Level Explorer',
    description: 'Complete 10 levels.',
    goal: 10,
    reward: 500,
    icon: Icons.stairs_rounded,
  ),
  DailyTask(
    id: 'no_hints',
    title: 'Clean Solver',
    description: 'Finish a level without hints.',
    goal: 1,
    reward: 200,
    icon: Icons.tips_and_updates_outlined,
  ),
  DailyTask(
    id: 'moves_200',
    title: 'Move Master',
    description: 'Make 200 ball moves.',
    goal: 200,
    reward: 300,
    icon: Icons.swap_horiz_rounded,
  ),
  DailyTask(
    id: 'sort_500',
    title: 'Sort Squad',
    description: 'Sort 500 balls.',
    goal: 500,
    reward: 400,
    icon: Icons.blur_circular_rounded,
  ),
  DailyTask(
    id: 'streak_5',
    title: 'On Fire',
    description: '5 flawless levels in a row.',
    goal: 1,
    reward: 600,
    icon: Icons.local_fire_department_rounded,
  ),
];

class DailyTasksScreen extends StatefulWidget {
  const DailyTasksScreen({super.key});

  @override
  State<DailyTasksScreen> createState() => _DailyTasksScreenState();
}

class _DailyTasksScreenState extends State<DailyTasksScreen> {
  GameStorage? _storage;

  @override
  void initState() {
    super.initState();
    Insight.screen('levels');
    _load();
  }

  Future<void> _load() async {
    final GameStorage s = await GameStorage.instance();
    await s.ensureDailyReset();
    if (!mounted) return;
    setState(() => _storage = s);
  }

  Future<void> _claim(DailyTask t) async {
    if (_storage == null) return;
    await _storage!.claimDaily(t.id);
    // Add reward to best score if higher (a simple reward model).
    final int newBest = _storage!.bestScore + t.reward;
    await _storage!.setBestScore(newBest);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset('assets/bg3_asset.webp', fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.45)),
          SafeArea(
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'DAILY TASKS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          shadows: <Shadow>[
                            Shadow(
                              color: Color(0xFF00E5FF),
                              blurRadius: 14,
                            ),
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
                            color: Colors.white,
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          itemCount: _tasks.length,
                          separatorBuilder: (BuildContext c, int i) =>
                              const SizedBox(height: 12),
                          itemBuilder: (BuildContext ctx, int i) {
                            final DailyTask t = _tasks[i];
                            final int progress = _storage!
                                .dailyProgress(t.id)
                                .clamp(0, t.goal);
                            final bool claimed =
                                _storage!.dailyClaimed(t.id);
                            final bool done = progress >= t.goal;
                            return _TaskCard(
                              task: t,
                              progress: progress,
                              claimed: claimed,
                              done: done,
                              onClaim: () => _claim(t),
                            );
                          },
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

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.progress,
    required this.claimed,
    required this.done,
    required this.onClaim,
  });

  final DailyTask task;
  final int progress;
  final bool claimed;
  final bool done;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final double frac = (progress / task.goal).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: Colors.white24),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF7A2BFF).withValues(alpha: 0.35),
            blurRadius: 18,
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.4),
              border: Border.all(color: const Color(0xFF00E5FF), width: 1.5),
              boxShadow: const <BoxShadow>[
                BoxShadow(color: Color(0xFF00E5FF), blurRadius: 12),
              ],
            ),
            child: Icon(task.icon, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  task.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  task.description,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: frac,
                    minHeight: 8,
                    backgroundColor: Colors.white12,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Color(0xFFFF2BD6)),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$progress / ${task.goal}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _rewardButton(),
        ],
      ),
    );
  }

  Widget _rewardButton() {
    if (claimed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'DONE',
          style: TextStyle(
            color: Colors.white70,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      );
    }
    if (done) {
      return GestureDetector(
        onTap: onClaim,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFFFF2BD6), Color(0xFF7A2BFF)],
            ),
            borderRadius: BorderRadius.circular(10),
            boxShadow: const <BoxShadow>[
              BoxShadow(color: Color(0xFFFF2BD6), blurRadius: 14),
            ],
          ),
          child: Text(
            'CLAIM ${task.reward}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        '+${task.reward}',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}
