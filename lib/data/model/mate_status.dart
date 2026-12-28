import 'dart:math';

import 'package:moldo/garden/avatar_catalog.dart';

class MateStatus {
  final String uid;
  final String nickname;
  final String? profileUrl;
  final String focusSubject;
  final String statusMessage;
  final String category; // '공부', '개발', '디자인', '독서', '기타' 등
  final bool isFocusing;
  final DateTime startTime;
  final int todayFocusMinutes; // 오늘 총 누적 집중 시간 (분)
  final List<int> weeklyGardenData; // 최근 7일 동안 심은 잔디 강도 (0 ~ 4)
  final List<int>? weeklyFocusMinutes; // 최근 7일 날짜별 집중 분, 이전 앱은 null
  final int reactionCount;
  final int avatarLevel;
  final Map<AvatarDecorationSlot, String> equippedAvatar;

  // 실시간 타이머 연동 추가 속성
  final String timerState; // 'idle', 'focusing', 'breaking', 'paused'
  final int targetDurationMinutes; // 목표 집중 또는 휴식 분
  final DateTime? currentSessionStartTime; // 현재 세션 시작 절대시각
  final List<String>? targetGroupIds; // null=구버전 전체 공개, []=모임 미반영
  final Map<String, int>? groupFocusSeconds;
  final String? groupFocusDate;

  bool targetsGroup(String groupId) =>
      targetGroupIds?.contains(groupId) ?? true;

  static const _silenceLimit = Duration(hours: 3);

  /// [now]에 보여 줄 상태. 예정된 끝에서 세 시간이 지나도록 소식이 없으면 대기
  /// 중으로 본다.
  ///
  /// 잠긴 휴대폰은 저절로 끝난 집중과 휴식을 앱이 깨어날 때에야 알리므로 그 전까지는
  /// 보낸 상태를 그대로 믿는다. 끝이 없는 멈춤은 멈춘 때부터 센다.
  MateStatus asOf(DateTime now) {
    final plannedEnd = (currentSessionStartTime ?? startTime)
        .add(Duration(minutes: targetDurationMinutes));
    if (timerState == 'idle' || now.difference(plannedEnd) < _silenceLimit) {
      return this;
    }
    return copyWith(
      timerState: 'idle',
      isFocusing: false,
      focusSubject: '',
      statusMessage: '',
    );
  }

  /// 모임 날짜와 오늘 합계는 함께 전송된다. 날짜가 없던 구버전은 그대로 표시한다.
  int focusMinutesOn(String day) =>
      groupFocusDate == null || groupFocusDate == day ? todayFocusMinutes : 0;

  MateStatus({
    required this.uid,
    required this.nickname,
    this.profileUrl,
    required this.focusSubject,
    required this.statusMessage,
    required this.category,
    required this.isFocusing,
    required this.startTime,
    required this.todayFocusMinutes,
    required this.weeklyGardenData,
    this.weeklyFocusMinutes,
    required this.reactionCount,
    this.avatarLevel = 1,
    this.equippedAvatar = const {},
    this.timerState = 'idle',
    this.targetDurationMinutes = 0,
    this.currentSessionStartTime,
    this.targetGroupIds,
    this.groupFocusSeconds,
    this.groupFocusDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'nickname': nickname,
      'profileUrl': profileUrl,
      'focusSubject': focusSubject,
      'statusMessage': statusMessage,
      'category': category,
      'isFocusing': isFocusing,
      'startTime': startTime.toIso8601String(),
      'todayFocusMinutes': todayFocusMinutes,
      'weeklyGardenData': weeklyGardenData,
      'weeklyFocusMinutes': weeklyFocusMinutes,
      'reactionCount': reactionCount,
      'avatarLevel': avatarLevel,
      'equippedAvatarItems': AvatarCatalog.encodeEquipped(equippedAvatar),
      'timerState': timerState,
      'targetDurationMinutes': targetDurationMinutes,
      'currentSessionStartTime': currentSessionStartTime?.toIso8601String(),
      'targetGroupIds': targetGroupIds,
      'groupFocusSeconds': groupFocusSeconds,
      'groupFocusDate': groupFocusDate,
    };
  }

  factory MateStatus.fromMap(Map<String, dynamic> map) {
    return MateStatus(
      uid: map['uid'] ?? '',
      nickname: map['nickname'] ?? '몰두 메이트',
      profileUrl: map['profileUrl'],
      focusSubject: map['focusSubject'] ?? '',
      statusMessage: map['statusMessage'] ?? '',
      category: map['category'] ?? '기타',
      isFocusing: map['isFocusing'] ?? false,
      startTime: map['startTime'] != null
          ? DateTime.parse(map['startTime'])
          : DateTime.fromMillisecondsSinceEpoch(0),
      todayFocusMinutes: map['todayFocusMinutes'] ?? 0,
      weeklyFocusMinutes: _weekOfNumbers(map['weeklyFocusMinutes']),
      weeklyGardenData: _weekOfNumbers(map['weeklyGardenData']) ??
          const [0, 0, 0, 0, 0, 0, 0],
      reactionCount: map['reactionCount'] ?? 0,
      avatarLevel: switch (map['avatarLevel']) {
        final num level when level >= 1 => level.toInt(),
        _ => 1,
      },
      equippedAvatar: AvatarCatalog.decodeEquipped(map['equippedAvatarItems']),
      timerState: map['timerState'] ?? 'idle',
      targetDurationMinutes: map['targetDurationMinutes'] ?? 0,
      currentSessionStartTime: map['currentSessionStartTime'] != null
          ? DateTime.parse(map['currentSessionStartTime'])
          : null,
      targetGroupIds: map.containsKey('targetGroupIds')
          ? List<String>.from(map['targetGroupIds'] ?? const [])
          : null,
      groupFocusSeconds: map.containsKey('groupFocusSeconds')
          ? (map['groupFocusSeconds'] as Map? ?? const {}).map(
              (key, value) => MapEntry('$key', (value as num).toInt()),
            )
          : null,
      groupFocusDate: map['groupFocusDate'] as String?,
    );
  }

  MateStatus copyWith({
    String? uid,
    String? nickname,
    String? profileUrl,
    String? focusSubject,
    String? statusMessage,
    String? category,
    bool? isFocusing,
    DateTime? startTime,
    int? todayFocusMinutes,
    List<int>? weeklyGardenData,
    List<int>? weeklyFocusMinutes,
    int? reactionCount,
    int? avatarLevel,
    Map<AvatarDecorationSlot, String>? equippedAvatar,
    String? timerState,
    int? targetDurationMinutes,
    DateTime? currentSessionStartTime,
    List<String>? targetGroupIds,
    Map<String, int>? groupFocusSeconds,
    String? groupFocusDate,
  }) {
    return MateStatus(
      uid: uid ?? this.uid,
      nickname: nickname ?? this.nickname,
      profileUrl: profileUrl ?? this.profileUrl,
      focusSubject: focusSubject ?? this.focusSubject,
      statusMessage: statusMessage ?? this.statusMessage,
      category: category ?? this.category,
      isFocusing: isFocusing ?? this.isFocusing,
      startTime: startTime ?? this.startTime,
      todayFocusMinutes: todayFocusMinutes ?? this.todayFocusMinutes,
      weeklyGardenData: weeklyGardenData ?? this.weeklyGardenData,
      weeklyFocusMinutes: weeklyFocusMinutes ?? this.weeklyFocusMinutes,
      reactionCount: reactionCount ?? this.reactionCount,
      avatarLevel: avatarLevel ?? this.avatarLevel,
      equippedAvatar: equippedAvatar ?? this.equippedAvatar,
      timerState: timerState ?? this.timerState,
      targetDurationMinutes:
          targetDurationMinutes ?? this.targetDurationMinutes,
      currentSessionStartTime:
          currentSessionStartTime ?? this.currentSessionStartTime,
      targetGroupIds: targetGroupIds ?? this.targetGroupIds,
      groupFocusSeconds: groupFocusSeconds ?? this.groupFocusSeconds,
      groupFocusDate: groupFocusDate ?? this.groupFocusDate,
    );
  }

  /// 다른 기기가 보낸 값은 믿지 않고, 7일치 수일 때만 쓴다.
  static List<int>? _weekOfNumbers(Object? value) {
    if (value is! List ||
        value.length != 7 ||
        value.any((day) => day is! num)) {
      return null;
    }
    return [for (final day in value) (day as num).toInt()];
  }

  // 로컬 시뮬레이션용 Mock 데이터를 생성하는 헬퍼 팩토리
  factory MateStatus.createMock({
    required String uid,
    required String nickname,
    required String category,
    required String focusSubject,
    required String statusMessage,
    required bool isFocusing,
    required int todayFocusMinutes,
    int reactionCount = 0,
    String timerState = 'idle',
    int targetDurationMinutes = 0,
    DateTime? currentSessionStartTime,
    List<String>? targetGroupIds,
    Map<String, int>? groupFocusSeconds,
    String? groupFocusDate,
  }) {
    final rand = Random();
    final garden = List.generate(7, (_) => rand.nextInt(5)); // 0~4 무작위 잔디 강도
    return MateStatus(
      uid: uid,
      nickname: nickname,
      profileUrl: null,
      focusSubject: focusSubject,
      statusMessage: statusMessage,
      category: category,
      isFocusing: isFocusing,
      startTime: DateTime.now().subtract(Duration(minutes: rand.nextInt(120))),
      todayFocusMinutes: todayFocusMinutes,
      weeklyGardenData: garden,
      weeklyFocusMinutes: [for (final intensity in garden) intensity * 40],
      reactionCount: reactionCount,
      timerState: timerState,
      targetDurationMinutes: targetDurationMinutes,
      currentSessionStartTime: currentSessionStartTime,
      targetGroupIds: targetGroupIds,
      groupFocusSeconds: groupFocusSeconds,
      groupFocusDate: groupFocusDate,
    );
  }
}
