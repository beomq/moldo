import 'package:hive_ce/hive_ce.dart';

class PersonalGoalStore {
  const PersonalGoalStore();

  static const secondsKey = 'user_target_goal_seconds';
  static const legacyMinutesKey = 'user_target_goal_minutes';
  static const _dayKeyPrefix = 'user_target_goal_day_v1_';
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

  /// 목표를 바꾸면 [day]의 목표도 함께 바뀐다. [day]를 비우면 오늘이다.
  Future<void> write(Box<dynamic> box, int seconds, {String? day}) async {
    if (seconds < minimumSeconds) {
      throw RangeError.range(
        seconds,
        minimumSeconds,
        null,
        'seconds',
      );
    }
    final goalDay = day ?? DateTime.now().toIso8601String().substring(0, 10);
    await box.putAll({secondsKey: seconds, '$_dayKeyPrefix$goalDay': seconds});
  }

  /// 그날의 내 하루 목표(초). 날짜별로 저장하기 전의 날이면 null이다.
  int? readDay(Box<dynamic> box, String day) =>
      box.get('$_dayKeyPrefix$day') as int?;

  /// 그날의 목표가 아직 없을 때만 지금 목표를 그날의 목표로 남긴다.
  Future<void> saveDayIfAbsent(Box<dynamic> box, String day) async {
    final seconds = await read(box);
    if (readDay(box, day) != null) return;
    await box.put('$_dayKeyPrefix$day', seconds);
  }
}

const personalGoalStore = PersonalGoalStore();
