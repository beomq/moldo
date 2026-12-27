/// 하루 진행률을 세는 데 필요한 기록 하나.
typedef DayFocus = ({Duration focused, bool hasGoal});

/// 그날의 내 하루 목표로 센 진행률. 자유 집중은 넣지 않고 따로 둔다.
class DailyProgress {
  const DailyProgress._({
    required this.goalSeconds,
    required this.goalFocused,
    required this.freeFocused,
  });

  final int goalSeconds;

  /// 모임과 "이번만"까지, 목표를 두고 집중한 시간.
  final Duration goalFocused;
  final Duration freeFocused;

  bool get hasGoalFocus => goalFocused > Duration.zero;

  double get percent => goalProgressPercent(
        focusedSeconds: goalFocused.inSeconds,
        goalSeconds: goalSeconds,
      );

  /// [goalSeconds]는 그날 저장된 목표다. 저장된 목표가 없는 날은 null을 돌려준다.
  static DailyProgress? of(
    Iterable<DayFocus> records, {
    required int? goalSeconds,
  }) {
    if (goalSeconds == null) return null;
    Duration total({required bool hasGoal}) => records
        .where((record) => record.hasGoal == hasGoal)
        .fold(Duration.zero, (sum, record) => sum + record.focused);
    return DailyProgress._(
      goalSeconds: goalSeconds,
      goalFocused: total(hasGoal: true),
      freeFocused: total(hasGoal: false),
    );
  }
}

/// 목표를 넘기면 100%보다 커진다.
double goalProgressPercent({
  required int focusedSeconds,
  required int goalSeconds,
}) =>
    goalSeconds > 0 ? focusedSeconds / goalSeconds * 100 : 0;
