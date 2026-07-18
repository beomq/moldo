import 'dart:math';

/// 순수 Dart 타이머 엔진.
/// Flutter 의존성 없이 타이머 상태 전이 및 보상 계산을 담당합니다.
class TimerEngine {
  TimerEngine._();

  /// 총 집중 시간 계산 (짝수 인덱스)
  static Duration getTotalStudyTime(List<Duration> studyAndBreakTime) {
    final studyTimes = <Duration>[
      for (int i = 0; i < studyAndBreakTime.length; i += 2)
        studyAndBreakTime[i],
    ];
    if (studyTimes.isEmpty) return Duration.zero;
    return studyTimes.reduce((a, b) => a + b);
  }

  /// 총 휴식 시간 계산 (홀수 인덱스)
  static Duration getTotalBreakTime(List<Duration> studyAndBreakTime) {
    final breakTimes = <Duration>[
      for (int i = 1; i < studyAndBreakTime.length; i += 2)
        studyAndBreakTime[i],
    ];
    if (breakTimes.isEmpty) return Duration.zero;
    return breakTimes.reduce((a, b) => a + b);
  }

  /// 최소~최대 사이 랜덤 Duration 생성
  static Duration getRandomDuration(Duration min, Duration max) {
    final range = max.inSeconds - min.inSeconds;
    if (range <= 0) return min;
    final randomSeconds = Random().nextInt(range + 1);
    return min + Duration(seconds: randomSeconds);
  }

  /// 남은 시간을 UI 표시용 정수 초로 올림 처리한다.
  ///
  /// DateTime deadline 기반 타이머에서 24:59.001 같은 값이 Duration.inSeconds로
  /// 24:59가 아니라 24:58처럼 보이는 바닥 내림 문제를 막는다.
  static Duration ceilToWholeSecond(Duration duration) {
    if (duration <= Duration.zero) return Duration.zero;
    return Duration(seconds: (duration.inMilliseconds + 999) ~/ 1000);
  }

  /// Duration → HH:MM:SS.mmm 문자열
  static String durationToString(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    final twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    final threeDigitMs =
        duration.inMilliseconds.remainder(1000).toString().padLeft(3, '0');
    return '${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds.$threeDigitMs';
  }

  /// HH:MM:SS.mmm 문자열 → Duration
  static Duration stringToDuration(String input) {
    final parts = input.split('.');
    var milliseconds = 0;
    if (parts.length > 1) milliseconds = int.parse(parts[1]);
    final timeParts = parts[0].split(':');
    var hours = 0, minutes = 0, seconds = 0;

    if (timeParts.length == 3) {
      hours = int.parse(timeParts[0]);
      minutes = int.parse(timeParts[1]);
      seconds = int.parse(timeParts[2]);
    } else if (timeParts.length == 2) {
      minutes = int.parse(timeParts[0]);
      seconds = int.parse(timeParts[1]);
    } else if (timeParts.length == 1) {
      seconds = int.parse(timeParts[0]);
    }

    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
    );
  }
}

/// 보상 계산 순수 함수
class RewardCalculator {
  RewardCalculator._();

  static int neededExp(int level) {
    switch (level) {
      case 1:
        return 100;
      case 2:
        return 250;
      case 3:
        return 500;
      case 4:
        return 1000;
      default:
        return 9999;
    }
  }

  static RewardResult calculate({
    required int focusMinutes,
    required int focusScore,
    required int currentLevel,
    required int currentExp,
  }) {
    var earnedExp = focusMinutes * 2;
    if (focusScore >= 4) {
      earnedExp += (focusScore == 5) ? 30 : 20;
    }
    if (earnedExp == 0 && focusMinutes >= 0) {
      earnedExp = 5;
    }

    var earnedGems = (focusMinutes / 10).floor() * 2;
    if (focusScore >= 4) {
      earnedGems += (focusScore == 5) ? 10 : 5;
    }

    var newExp = currentExp;
    var newLevel = currentLevel;
    if (newLevel < 5) {
      newExp += earnedExp;
      while (newLevel < 5 && newExp >= neededExp(newLevel)) {
        newExp -= neededExp(newLevel);
        newLevel += 1;
      }
      if (newLevel >= 5) newExp = 0;
    }

    return RewardResult(
      earnedExp: earnedExp,
      earnedGems: earnedGems,
      newLevel: newLevel,
      newExp: newExp,
    );
  }

  /// 일일 목표 달성 보너스 계산
  static RewardResult calculateDailyGoalBonus({
    required int currentLevel,
    required int currentExp,
  }) {
    const bonusExp = 50;
    const bonusGems = 20;

    var newExp = currentExp + bonusExp;
    var newLevel = currentLevel;
    if (newLevel < 5) {
      while (newLevel < 5 && newExp >= neededExp(newLevel)) {
        newExp -= neededExp(newLevel);
        newLevel += 1;
      }
      if (newLevel >= 5) newExp = 0;
    }

    return RewardResult(
      earnedExp: bonusExp,
      earnedGems: bonusGems,
      newLevel: newLevel,
      newExp: newExp,
    );
  }
}

class RewardResult {
  final int earnedExp;
  final int earnedGems;
  final int newLevel;
  final int newExp;

  const RewardResult({
    required this.earnedExp,
    required this.earnedGems,
    required this.newLevel,
    required this.newExp,
  });
}
