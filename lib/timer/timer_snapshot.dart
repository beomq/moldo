import 'package:moldo/core/status.dart';

/// 앱이 종료돼도 타이머를 이어갈 수 있도록 저장하는 상태.
class TimerSnapshot {
  const TimerSnapshot({
    required this.phase,
    this.isSettling = false,
    required this.savedAt,
    required this.deadline,
    required this.timeline,
    required this.focusInterval,
    required this.focusElapsed,
    required this.focusRemaining,
    required this.breakMin,
    required this.breakMax,
    required this.plannedBreak,
    required this.breakTotal,
    required this.breakElapsed,
    required this.breakRemaining,
  });

  factory TimerSnapshot.fromMap(Map<dynamic, dynamic> map) {
    Duration read(String key) => Duration(milliseconds: map[key] as int);
    final deadline = map['deadline'] as String?;
    return TimerSnapshot(
      phase: TimerPhase.values.byName(map['phase'] as String),
      isSettling: map['isSettling'] == true,
      savedAt: DateTime.parse(map['savedAt'] as String),
      deadline: deadline == null ? null : DateTime.parse(deadline),
      timeline: [
        for (final value in map['timeline'] as Iterable)
          Duration(milliseconds: value as int),
      ],
      focusInterval: read('focusInterval'),
      focusElapsed: read('focusElapsed'),
      focusRemaining: read('focusRemaining'),
      breakMin: read('breakMin'),
      breakMax: read('breakMax'),
      plannedBreak: read('plannedBreak'),
      breakTotal: read('breakTotal'),
      breakElapsed: read('breakElapsed'),
      breakRemaining: read('breakRemaining'),
    );
  }

  final TimerPhase phase;
  final bool isSettling;
  final DateTime savedAt;

  /// 진행 중인 페이즈가 끝나는 시각. 멈춰 있으면 null이다.
  final DateTime? deadline;

  /// 이미 끝난 집중과 휴식. 집중부터 번갈아 쌓인다.
  final List<Duration> timeline;
  final Duration focusInterval;
  final Duration focusElapsed;
  final Duration focusRemaining;
  final Duration breakMin;
  final Duration breakMax;
  final Duration plannedBreak;
  final Duration breakTotal;
  final Duration breakElapsed;
  final Duration breakRemaining;

  Map<String, dynamic> toMap() => {
        'phase': phase.name,
        if (isSettling) 'isSettling': true,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'deadline': deadline?.toUtc().toIso8601String(),
        'timeline': [for (final item in timeline) item.inMilliseconds],
        'focusInterval': focusInterval.inMilliseconds,
        'focusElapsed': focusElapsed.inMilliseconds,
        'focusRemaining': focusRemaining.inMilliseconds,
        'breakMin': breakMin.inMilliseconds,
        'breakMax': breakMax.inMilliseconds,
        'plannedBreak': plannedBreak.inMilliseconds,
        'breakTotal': breakTotal.inMilliseconds,
        'breakElapsed': breakElapsed.inMilliseconds,
        'breakRemaining': breakRemaining.inMilliseconds,
      };
}
