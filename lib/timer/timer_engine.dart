import 'dart:math';

import 'package:moldo/core/utils/duration_formatter.dart';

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
    const second = Duration.microsecondsPerSecond;
    return Duration(seconds: (duration.inMicroseconds + second - 1) ~/ second);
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

  /// 기록에 저장된 목표 시간이 있는지. 목표가 없는 모임의 집중은 0이다.
  static bool hasTarget(String targetedStudyTime) =>
      stringToDuration(targetedStudyTime) > Duration.zero;

  /// 저장된 기록은 위젯·모임과 같은 단위로 읽고, 예전의 분:초와 초도 받는다.
  static Duration stringToDuration(String input) {
    final duration = tryParseStudyDuration(input);
    if (duration != null) return duration;

    final parts = input.split(':');
    final seconds = double.parse(parts.last);
    return Duration(
      hours: parts.length == 3 ? int.parse(parts.first) : 0,
      minutes: parts.length >= 2 ? int.parse(parts[parts.length - 2]) : 0,
      microseconds: (seconds * Duration.microsecondsPerSecond).round(),
    );
  }
}
