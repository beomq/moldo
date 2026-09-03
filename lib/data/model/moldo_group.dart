import 'dart:math';

class MoldoGroup {
  final String groupId;
  final String groupName;
  final String description;
  final String category;
  final bool isApprovalRequired;
  final String inviteCode;
  final String creatorUid;
  final List<String> members;
  final List<String> waitingMembers;
  final List<Map<String, dynamic>> guestbook; // 방명록 리스트
  final DateTime createdAt;

  // 게임 및 진입제한 신규 필드
  final int minLevel; // 가입 제한 최소 레벨 (1 ~ 5)
  final String bossName; // 현재 출현한 게으름 몬스터 이름
  final int bossMaxHp; // 보스 최대 체력
  final int bossCurrentHp; // 보스 현재 체력
  final int bossRewardGems; // 격파 시 보상 젬 수
  final String bossSpawnId;

  // 출석체크 및 약속/벌금 설정 필드 [NEW]
  final List<String> checkedInMembers; // 오늘 출석을 완료한 멤버 목록
  final String checkedInDate;
  final String meetTime; // 모임 약속 시각 (예: "07:00" 또는 "none")
  final int penaltyGems; // 지각 시 차감 벌금 젬 수 (예: 10)
  final List<String> excusedMembers; // 오늘 사전 불참을 신청한 멤버 목록 [NEW]
  final String excusedDate;
  final List<String> kickedMembers; // 강퇴당한 멤버 UID 목록 [NEW]
  final List<int> meetDays;
  final int targetStudySeconds; // 하루 집중 목표 (초 단위, 시분초 자유 설정) [NEW]
  final List<String> focusSchedules; // 고정 집중 시간대 ["HH:mm", ...] [NEW]
  final Map<String, dynamic>
      gameScores; // 집중 게임 스코어 보드 데이터 (예: {uid: {gameId: score}}) [NEW]

  MoldoGroup({
    required this.groupId,
    required this.groupName,
    required this.description,
    required this.category,
    required this.isApprovalRequired,
    required this.inviteCode,
    required this.creatorUid,
    required this.members,
    required this.waitingMembers,
    required this.guestbook,
    required this.createdAt,
    this.minLevel = 1,
    this.bossName = '침대요정 🛌',
    this.bossMaxHp = 1000,
    this.bossCurrentHp = 1000,
    this.bossRewardGems = 100,
    this.bossSpawnId = '',
    this.checkedInMembers = const [],
    this.checkedInDate = '',
    this.meetTime = 'none',
    this.penaltyGems = 10,
    this.excusedMembers = const [],
    this.excusedDate = '',
    this.kickedMembers = const [],
    this.meetDays = const [],
    this.targetStudySeconds = 3600,
    this.focusSchedules = const [],
    this.gameScores = const {},
  });

  Map<String, dynamic> toMap() {
    return {
      'groupId': groupId,
      'groupName': groupName,
      'description': description,
      'category': category,
      'isApprovalRequired': isApprovalRequired,
      'inviteCode': inviteCode,
      'creatorUid': creatorUid,
      'members': members,
      'waitingMembers': waitingMembers,
      'guestbook': guestbook,
      'createdAt': createdAt.toIso8601String(),
      'minLevel': minLevel,
      'bossName': bossName,
      'bossMaxHp': bossMaxHp,
      'bossCurrentHp': bossCurrentHp,
      'bossRewardGems': bossRewardGems,
      'bossSpawnId': bossSpawnId,
      'checkedInMembers': checkedInMembers,
      'checkedInDate': checkedInDate,
      'meetTime': meetTime,
      'penaltyGems': penaltyGems,
      'excusedMembers': excusedMembers,
      'excusedDate': excusedDate,
      'kickedMembers': kickedMembers,
      'gameScores': gameScores,
      'meetDays': meetDays,
      'targetStudySeconds': targetStudySeconds,
      'focusSchedules': focusSchedules,
    };
  }

  factory MoldoGroup.fromMap(Map<String, dynamic> map) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final checkedInDate = map['checkedInDate'] as String? ?? '';
    final excusedDate = map['excusedDate'] as String? ?? '';
    return MoldoGroup(
      groupId: map['groupId'] ?? '',
      groupName: map['groupName'] ?? '',
      description: map['description'] ?? '',
      category: map['category'] ?? '기타',
      isApprovalRequired: map['isApprovalRequired'] ?? false,
      inviteCode: map['inviteCode'] ?? '',
      creatorUid: map['creatorUid'] ?? '',
      members: List<String>.from(map['members'] ?? []),
      waitingMembers: List<String>.from(map['waitingMembers'] ?? []),
      guestbook: List<Map<String, dynamic>>.from(
          (map['guestbook'] ?? []).map((x) => Map<String, dynamic>.from(x))),
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'])
          : DateTime.now(),
      minLevel: map['minLevel'] ?? 1,
      bossName: map['bossName'] ?? '침대요정 🛌',
      bossMaxHp: map['bossMaxHp'] ?? 1000,
      bossCurrentHp: map['bossCurrentHp'] ?? 1000,
      bossRewardGems: map['bossRewardGems'] ?? 100,
      bossSpawnId: map['bossSpawnId'] ?? map['bossName'] ?? 'legacy',
      checkedInMembers: checkedInDate == today
          ? List<String>.from(map['checkedInMembers'] ?? [])
          : const [],
      checkedInDate: checkedInDate,
      meetTime: map['meetTime'] ?? 'none',
      penaltyGems: map['penaltyGems'] ?? 10,
      excusedMembers: excusedDate == today
          ? List<String>.from(map['excusedMembers'] ?? [])
          : const [],
      excusedDate: excusedDate,
      kickedMembers: List<String>.from(map['kickedMembers'] ?? []),
      gameScores: Map<String, dynamic>.from(map['gameScores'] ?? {}),
      meetDays: List<int>.from(map['meetDays'] ?? const []),
      targetStudySeconds:
          map['targetStudySeconds'] ?? ((map['targetStudyMinutes'] ?? 50) * 60),
      focusSchedules: List<String>.from(map['focusSchedules'] ?? const []),
    );
  }

  MoldoGroup copyWith({
    String? groupId,
    String? groupName,
    String? description,
    String? category,
    bool? isApprovalRequired,
    String? inviteCode,
    String? creatorUid,
    List<String>? members,
    List<String>? waitingMembers,
    List<Map<String, dynamic>>? guestbook,
    DateTime? createdAt,
    int? minLevel,
    String? bossName,
    int? bossMaxHp,
    int? bossCurrentHp,
    int? bossRewardGems,
    String? bossSpawnId,
    List<String>? checkedInMembers,
    String? checkedInDate,
    String? meetTime,
    int? penaltyGems,
    List<String>? excusedMembers,
    String? excusedDate,
    List<String>? kickedMembers,
    Map<String, dynamic>? gameScores,
    List<int>? meetDays,
    int? targetStudySeconds,
    List<String>? focusSchedules,
  }) {
    return MoldoGroup(
      groupId: groupId ?? this.groupId,
      groupName: groupName ?? this.groupName,
      description: description ?? this.description,
      category: category ?? this.category,
      isApprovalRequired: isApprovalRequired ?? this.isApprovalRequired,
      inviteCode: inviteCode ?? this.inviteCode,
      creatorUid: creatorUid ?? this.creatorUid,
      members: members ?? this.members,
      waitingMembers: waitingMembers ?? this.waitingMembers,
      guestbook: guestbook ?? this.guestbook,
      createdAt: createdAt ?? this.createdAt,
      minLevel: minLevel ?? this.minLevel,
      bossName: bossName ?? this.bossName,
      bossMaxHp: bossMaxHp ?? this.bossMaxHp,
      bossCurrentHp: bossCurrentHp ?? this.bossCurrentHp,
      bossRewardGems: bossRewardGems ?? this.bossRewardGems,
      bossSpawnId: bossSpawnId ?? this.bossSpawnId,
      checkedInMembers: checkedInMembers ?? this.checkedInMembers,
      checkedInDate: checkedInDate ?? this.checkedInDate,
      meetTime: meetTime ?? this.meetTime,
      penaltyGems: penaltyGems ?? this.penaltyGems,
      excusedMembers: excusedMembers ?? this.excusedMembers,
      excusedDate: excusedDate ?? this.excusedDate,
      kickedMembers: kickedMembers ?? this.kickedMembers,
      gameScores: gameScores ?? this.gameScores,
      meetDays: meetDays ?? this.meetDays,
      targetStudySeconds: targetStudySeconds ?? this.targetStudySeconds,
      focusSchedules: focusSchedules ?? this.focusSchedules,
    );
  }

  static String generateInviteCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random();
    return List.generate(6, (index) => chars[rand.nextInt(chars.length)])
        .join();
  }
}
