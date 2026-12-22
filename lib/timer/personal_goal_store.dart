import 'package:hive_ce/hive_ce.dart';

class PersonalGoalStore {
  const PersonalGoalStore();

  static const secondsKey = 'user_target_goal_seconds';
  static const legacyMinutesKey = 'user_target_goal_minutes';
  static const minimumSeconds = 15 * 60;
  static const defaultSeconds = 2 * 60 * 60;

  Future<int> read(Box<dynamic> box) async {
    final storedSeconds = box.get(secondsKey);
    if (storedSeconds is int && storedSeconds >= minimumSeconds) {
      return storedSeconds;
    }

    final legacyMinutes = box.get(legacyMinutesKey);
    final migratedSeconds = legacyMinutes is int
        ? (legacyMinutes * 60).clamp(minimumSeconds, 1 << 31)
        : defaultSeconds;
    await box.put(secondsKey, migratedSeconds);
    return migratedSeconds;
  }

  Future<void> write(Box<dynamic> box, int seconds) async {
    if (seconds < minimumSeconds) {
      throw RangeError.range(
        seconds,
        minimumSeconds,
        null,
        'seconds',
      );
    }
    await box.put(secondsKey, seconds);
  }
}

const personalGoalStore = PersonalGoalStore();
