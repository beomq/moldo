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
  final int reactionCount;
  final int avatarLevel;
  final Map<AvatarDecorationSlot, String> equippedAvatar;

  // 실시간 타이머 연동 추가 속성
  final String timerState; // 'idle', 'focusing', 'breaking'
  final int targetDurationMinutes; // 목표 집중 또는 휴식 분
  final DateTime? currentSessionStartTime; // 현재 세션 시작 절대시각
  final List<String>? targetGroupIds; // null=구버전 전체 공개, []=모임 미반영
  final Map<String, int>? groupFocusSeconds;
  final String? groupFocusDate;

  bool targetsGroup(String groupId) =>
      targetGroupIds?.contains(groupId) ?? true;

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
      weeklyGardenData:
          List<int>.from(map['weeklyGardenData'] ?? [0, 0, 0, 0, 0, 0, 0]),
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
