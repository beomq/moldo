import 'package:hive/hive.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/session_choice.dart';

class ActiveSessionSnapshot {
  const ActiveSessionSnapshot({
    required this.userId,
    required this.settlementId,
    required this.rewardDay,
    required this.phase,
    required this.savedAt,
    required this.phaseDeadline,
    required this.elapsedFocusBeforePhase,
    required this.phaseElapsedFocus,
    this.elapsedBreakBeforePhase = Duration.zero,
    this.phaseElapsedBreak = Duration.zero,
    required this.phaseRemaining,
    required this.primaryGoal,
    required this.targetGroups,
    this.timeline = const [],
    this.config,
    this.currentBreakDuration = Duration.zero,
  });

  static const version = 3;

  final String userId;
  final String settlementId;
  final String rewardDay;
  final String phase;
  final DateTime savedAt;
  final DateTime? phaseDeadline;
  final Duration elapsedFocusBeforePhase;
  final Duration phaseElapsedFocus;
  final Duration elapsedBreakBeforePhase;
  final Duration phaseElapsedBreak;
  final Duration phaseRemaining;
  final SessionGoal primaryGoal;
  final List<SessionGoal> targetGroups;
  final List<Duration> timeline;
  final SessionConfig? config;
  final Duration currentBreakDuration;

  SessionStartPlan get plan => SessionStartPlan(
        primaryGoal: primaryGoal,
        targetGroups: targetGroups,
      );

  Map<String, dynamic> toMap() => {
        'version': version,
        'userId': userId,
        'settlementId': settlementId,
        'rewardDay': rewardDay,
        'phase': phase,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'phaseDeadline': phaseDeadline?.toUtc().toIso8601String(),
        'elapsedFocusBeforePhase': elapsedFocusBeforePhase.inMilliseconds,
        'phaseElapsedFocus': phaseElapsedFocus.inMilliseconds,
        'elapsedBreakBeforePhase': elapsedBreakBeforePhase.inMilliseconds,
        'phaseElapsedBreak': phaseElapsedBreak.inMilliseconds,
        'phaseRemaining': phaseRemaining.inMilliseconds,
        'primaryGoal': _goalToMap(primaryGoal),
        'targetGroups': targetGroups.map(_goalToMap).toList(growable: false),
        'timeline': timeline
            .map((duration) => duration.inMilliseconds)
            .toList(growable: false),
        'config': config?.toMap(),
        'currentBreakDuration': currentBreakDuration.inMilliseconds,
      };

  factory ActiveSessionSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final snapshotVersion = map['version'];
    if (snapshotVersion != 1 &&
        snapshotVersion != 2 &&
        snapshotVersion != version) {
      throw const FormatException('지원하지 않는 세션 스냅샷 버전입니다.');
    }
    try {
      final rawGroups = map['targetGroups'] as Iterable? ?? const [];
      final deadline = map['phaseDeadline'];
      return ActiveSessionSnapshot(
        userId: map['userId'] as String,
        settlementId: map['settlementId'] as String,
        rewardDay: map['rewardDay'] as String,
        phase: map['phase'] as String,
        savedAt: DateTime.parse(map['savedAt'] as String).toUtc(),
        phaseDeadline:
            deadline is String ? DateTime.parse(deadline).toUtc() : null,
        elapsedFocusBeforePhase:
            Duration(milliseconds: map['elapsedFocusBeforePhase'] as int),
        phaseElapsedFocus:
            Duration(milliseconds: map['phaseElapsedFocus'] as int),
        elapsedBreakBeforePhase: Duration(
          milliseconds: map['elapsedBreakBeforePhase'] as int? ?? 0,
        ),
        phaseElapsedBreak: Duration(
          milliseconds: map['phaseElapsedBreak'] as int? ?? 0,
        ),
        phaseRemaining: Duration(milliseconds: map['phaseRemaining'] as int),
        primaryGoal: _goalFromMap(
          Map<dynamic, dynamic>.from(map['primaryGoal'] as Map),
        ),
        targetGroups: rawGroups
            .map(
              (value) => _goalFromMap(Map<dynamic, dynamic>.from(value as Map)),
            )
            .toList(growable: false),
        timeline: snapshotVersion >= 3
            ? (map['timeline'] as Iterable)
                .map((value) => Duration(milliseconds: value as int))
                .toList(growable: false)
            : _legacyTimeline(map),
        config: snapshotVersion >= 3 && map['config'] is Map
            ? SessionConfig.fromMap(
                Map<String, dynamic>.from(map['config'] as Map),
              )
            : null,
        currentBreakDuration: Duration(
          milliseconds: map['currentBreakDuration'] as int? ?? 0,
        ),
      );
    } on Object catch (error) {
      throw FormatException('손상된 세션 스냅샷입니다.', error);
    }
  }

  static List<Duration> _legacyTimeline(Map<dynamic, dynamic> map) {
    final focus = Duration(
      milliseconds: map['elapsedFocusBeforePhase'] as int,
    );
    final rest = Duration(
      milliseconds: map['elapsedBreakBeforePhase'] as int? ?? 0,
    );
    return focus == Duration.zero && rest == Duration.zero
        ? const []
        : [focus, rest];
  }

  static Map<String, dynamic> _goalToMap(SessionGoal goal) => {
        'id': goal.id,
        'type': goal.type.name,
        'title': goal.title,
        'targetSeconds': goal.targetSeconds,
        'groupId': goal.groupId,
      };

  static SessionGoal _goalFromMap(Map<dynamic, dynamic> map) {
    return SessionGoal(
      id: map['id'] as String,
      type: SessionGoalType.values.byName(map['type'] as String),
      title: map['title'] as String,
      targetSeconds: map['targetSeconds'] as int,
      groupId: map['groupId'] as String?,
    );
  }
}

class ActiveSessionStore {
  static const key = 'active_timer_session_v1';
  Future<void> _tail = Future.value();

  Future<void> save(Box<dynamic> box, ActiveSessionSnapshot snapshot) {
    final operation = _tail.then((_) => box.put(key, snapshot.toMap()));
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<ActiveSessionSnapshot?> read(
    Box<dynamic> box, {
    required String userId,
  }) async {
    await _tail;
    final raw = box.get(key);
    if (raw is! Map) return null;
    try {
      final snapshot =
          ActiveSessionSnapshot.fromMap(Map<dynamic, dynamic>.from(raw));
      return snapshot.userId == userId ? snapshot : null;
    } on FormatException {
      await box.delete(key);
      return null;
    }
  }

  Future<void> clear(
    Box<dynamic> box, {
    required String settlementId,
  }) {
    final operation = _tail.then((_) async {
      final raw = box.get(key);
      if (raw is! Map || raw['settlementId'] != settlementId) return;
      await box.delete(key);
    });
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }
}

final activeSessionStore = ActiveSessionStore();
