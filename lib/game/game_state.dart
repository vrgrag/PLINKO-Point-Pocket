import 'dart:math';

import 'game_config.dart';

/// A single ball has a color id.
class Move {
  const Move(this.from, this.to);
  final int from;
  final int to;
}

class GameState {
  GameState._({
    required this.level,
    required this.tubes,
    required this.numColors,
  });

  final int level;
  final int numColors;

  /// List of tubes; each tube is a list of ball color ids (bottom-first).
  final List<List<int>> tubes;

  int moves = 0;
  int hintsUsed = 0;
  final List<Move> _history = <Move>[];

  int get moveCount => moves;
  int get tubeCount => tubes.length;

  bool get isSolved {
    for (final List<int> t in tubes) {
      if (t.isEmpty) continue;
      if (t.length != GameConfig.tubeCapacity) return false;
      final int c = t.first;
      for (final int b in t) {
        if (b != c) return false;
      }
    }
    return true;
  }

  /// Top ball of tube (or null if empty).
  int? topOf(int i) => tubes[i].isEmpty ? null : tubes[i].last;

  bool canMove(int from, int to) {
    if (from == to) return false;
    if (tubes[from].isEmpty) return false;
    if (tubes[to].length >= GameConfig.tubeCapacity) return false;
    if (tubes[to].isEmpty) return true;
    return tubes[to].last == tubes[from].last;
  }

  bool applyMove(int from, int to) {
    if (!canMove(from, to)) return false;
    final int ball = tubes[from].removeLast();
    tubes[to].add(ball);
    _history.add(Move(from, to));
    moves++;
    return true;
  }

  bool undo() {
    if (_history.isEmpty) return false;
    final Move m = _history.removeLast();
    // Reverse the move manually (no capacity/color check, we trust history).
    final int ball = tubes[m.to].removeLast();
    tubes[m.from].add(ball);
    return true;
  }

  /// Provides a hint by searching for a useful move. Returns null if none.
  Move? findHint() {
    // First: look for moves that complete or extend a monochrome stack.
    Move? bestFallback;
    for (int f = 0; f < tubes.length; f++) {
      if (tubes[f].isEmpty) continue;
      final int topColor = tubes[f].last;
      // Skip a tube that already looks solved-monochrome & doesn't help.
      final bool monoFull = tubes[f].length == GameConfig.tubeCapacity &&
          tubes[f].every((int b) => b == topColor);
      if (monoFull) continue;
      for (int t = 0; t < tubes.length; t++) {
        if (t == f) continue;
        if (!canMove(f, t)) continue;
        // Best: destination has same color at top.
        if (tubes[t].isNotEmpty && tubes[t].last == topColor) {
          return Move(f, t);
        }
        // Prefer empty tubes only if source is mixed (avoid trivial back moves).
        final bool sourceMixed =
            tubes[f].any((int b) => b != topColor);
        if (tubes[t].isEmpty && sourceMixed) {
          bestFallback ??= Move(f, t);
        }
      }
    }
    return bestFallback;
  }

  static GameState generate(int level) {
    final int numColors = GameConfig.colorsForLevel(level);
    final int emptyTubes = GameConfig.emptyTubesForLevel(level);
    final int totalTubes = numColors + emptyTubes;
    final Random rng = Random(level * 7919 + 31);

    // Start with a solved configuration: each color takes one tube full.
    // Use growable lists since balls are moved via add()/removeLast().
    final List<List<int>> tubes = List<List<int>>.generate(
      totalTubes,
      (int i) => i < numColors
          ? List<int>.generate(GameConfig.tubeCapacity, (_) => i)
          : <int>[],
    );

    // Scramble by making random legal reverse moves.
    // We do a large number of moves to ensure meaningful mixing.
    final int mixMoves = 40 + level * 6;
    for (int step = 0; step < mixMoves; step++) {
      // Pick a source with any balls.
      final List<int> nonEmpty = <int>[];
      for (int i = 0; i < tubes.length; i++) {
        if (tubes[i].isNotEmpty) nonEmpty.add(i);
      }
      if (nonEmpty.isEmpty) break;
      final int from = nonEmpty[rng.nextInt(nonEmpty.length)];
      // Candidate destinations with capacity left, from != to.
      final List<int> dests = <int>[];
      for (int i = 0; i < tubes.length; i++) {
        if (i == from) continue;
        if (tubes[i].length < GameConfig.tubeCapacity) dests.add(i);
      }
      if (dests.isEmpty) continue;
      final int to = dests[rng.nextInt(dests.length)];
      tubes[to].add(tubes[from].removeLast());
    }

    // Guarantee at least one empty tube for playability.
    if (!tubes.any((List<int> t) => t.isEmpty)) {
      // Find the tube with the fewest balls and evacuate it.
      int minIdx = 0;
      for (int i = 1; i < tubes.length; i++) {
        if (tubes[i].length < tubes[minIdx].length) minIdx = i;
      }
      while (tubes[minIdx].isNotEmpty) {
        int target = -1;
        for (int i = 0; i < tubes.length; i++) {
          if (i == minIdx) continue;
          if (tubes[i].length < GameConfig.tubeCapacity) {
            target = i;
            break;
          }
        }
        if (target == -1) break;
        tubes[target].add(tubes[minIdx].removeLast());
      }
    }

    return GameState._(
      level: level,
      tubes: tubes,
      numColors: numColors,
    );
  }
}
