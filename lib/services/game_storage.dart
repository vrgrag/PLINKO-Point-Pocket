import 'package:shared_preferences/shared_preferences.dart';

class GameStorage {
  GameStorage._(this._prefs);

  static GameStorage? _instance;
  final SharedPreferences _prefs;

  static Future<GameStorage> instance() async {
    if (_instance != null) return _instance!;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _instance = GameStorage._(prefs);
    return _instance!;
  }

  // Keys
  static const String _kLevel = 'current_level';
  static const String _kCompleted = 'completed_levels';
  static const String _kBestScore = 'best_score';
  static const String _kHintsUsed = 'hints_used';
  static const String _kTotalMoves = 'total_moves';
  static const String _kTotalSorted = 'total_sorted';
  static const String _kLastPerfectStreak = 'perfect_streak';
  static const String _kDailyDate = 'daily_date';
  static const String _kDailyProgressPrefix = 'daily_progress_';
  static const String _kDailyClaimedPrefix = 'daily_claimed_';

  int get currentLevel => _prefs.getInt(_kLevel) ?? 1;
  int get completedLevels => _prefs.getInt(_kCompleted) ?? 0;
  int get bestScore => _prefs.getInt(_kBestScore) ?? 0;
  int get hintsUsed => _prefs.getInt(_kHintsUsed) ?? 0;
  int get totalMoves => _prefs.getInt(_kTotalMoves) ?? 0;
  int get totalSorted => _prefs.getInt(_kTotalSorted) ?? 0;
  int get perfectStreak => _prefs.getInt(_kLastPerfectStreak) ?? 0;

  Future<void> setCurrentLevel(int v) => _prefs.setInt(_kLevel, v);
  Future<void> incrementCompleted() =>
      _prefs.setInt(_kCompleted, completedLevels + 1);
  Future<void> setBestScore(int v) => _prefs.setInt(_kBestScore, v);
  Future<void> incrementHintsUsed() =>
      _prefs.setInt(_kHintsUsed, hintsUsed + 1);
  Future<void> addMoves(int n) =>
      _prefs.setInt(_kTotalMoves, totalMoves + n);
  Future<void> addSorted(int n) =>
      _prefs.setInt(_kTotalSorted, totalSorted + n);
  Future<void> setPerfectStreak(int v) =>
      _prefs.setInt(_kLastPerfectStreak, v);

  // Daily tasks
  String _todayKey() {
    final DateTime now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  Future<void> ensureDailyReset() async {
    final String? d = _prefs.getString(_kDailyDate);
    final String today = _todayKey();
    if (d != today) {
      await _prefs.setString(_kDailyDate, today);
      // Clear progress and claimed
      for (final String k in _prefs.getKeys().toList()) {
        if (k.startsWith(_kDailyProgressPrefix) ||
            k.startsWith(_kDailyClaimedPrefix)) {
          await _prefs.remove(k);
        }
      }
    }
  }

  int dailyProgress(String taskId) =>
      _prefs.getInt('$_kDailyProgressPrefix$taskId') ?? 0;
  bool dailyClaimed(String taskId) =>
      _prefs.getBool('$_kDailyClaimedPrefix$taskId') ?? false;

  Future<void> addDailyProgress(String taskId, int amount) => _prefs.setInt(
        '$_kDailyProgressPrefix$taskId',
        dailyProgress(taskId) + amount,
      );

  Future<void> claimDaily(String taskId) =>
      _prefs.setBool('$_kDailyClaimedPrefix$taskId', true);
}
