import 'dart:async';
import 'dart:math';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/timer/reward_engine.dart';

/// 서버 없이 모임, 승인, 게임을 시뮬레이션하는 개발·테스트용 구현체.
class MockSocialService implements SocialService {
  final List<MateStatus> _mockMates = [];
  final List<MoldoGroup> _mockGroups = [];

  final StreamController<List<MateStatus>> _liveMatesController =
      StreamController<List<MateStatus>>.broadcast();
  final StreamController<List<MoldoGroup>> _groupsController =
      StreamController<List<MoldoGroup>>.broadcast();
  final Map<String, StreamController<MoldoGroup>> _groupDetailControllers = {};

  final Random _rand = Random();
  final Set<String> _processedBossAttacks = {};

  MockSocialService() {
    _initMockMates();
    _initMockGroups();
    Timer.periodic(const Duration(seconds: 5), (timer) {
      _simulateActivity();
    });
  }

  void _initMockMates() {
    final names = ['지은', '민수', '태현', '서윤', '준우', '혜원', '동현', '소희', '우진', '다은'];
    final categories = [
      '개발',
      '공부',
      '독서',
      '디자인',
      '공부',
      '개발',
      '기타',
      '독서',
      '공부',
      '디자인'
    ];
    final subjects = [
      '플러터 UI 코딩 중 💻',
      '토익 기출문제 풀이 📝',
      '인문학 도서 완독 도전 📖',
      '피그마 랜딩페이지 기획 🎨',
      '수학 II 개념 인강 📐',
      '알고리즘 백준 골드 달성 🚀',
      '하루 다이어리 정리 ✍️',
      '소설 해리포터 읽기 📚',
      '중국어 단어 100개 암기 🀄',
      '모바일 디자인 시스템 가이드 제작 📱'
    ];
    final message = [
      '오늘 안에 꼭 레이아웃 끝낸다!',
      '목표는 3시간 몰입하기',
      '하루 한 권 읽기 실천 중',
      '집중 안되면 물 한 잔 마시기',
      '이번 시험 꼭 1등급!',
      '머리 쥐나기 일보직전이지만 화이팅',
      '잔잔하게 생각 정리하는 시간',
      '책 속에 답이 있다',
      '하루 한 걸음씩 꾸준히',
      '레퍼런스 찾다가 시간 다 갔네..'
    ];

    for (int i = 0; i < names.length; i++) {
      _mockMates.add(
        MateStatus.createMock(
          uid: 'mock_user_$i',
          nickname: names[i],
          category: categories[i],
          focusSubject: subjects[i],
          statusMessage: message[i],
          isFocusing: _rand.nextBool(),
          todayFocusMinutes: 30 + _rand.nextInt(180),
          reactionCount: _rand.nextInt(20),
        ),
      );
    }
  }

  void _initMockGroups() {
    _mockGroups.addAll([
      MoldoGroup(
        groupId: 'group_dev_moldo',
        groupName: '모여서 각자 코딩 (모각코) 💻',
        description: '플러터, 백엔드 등 개발 직군 모여서 빡공합시다! 50분 몰두 룰.',
        category: '개발',
        isApprovalRequired: false,
        inviteCode: 'DEV123',
        creatorUid: 'mock_user_0',
        members: ['mock_user_0', 'mock_user_5', 'mock_user_9'],
        waitingMembers: [],
        targetStudySeconds: 50 * 60,
        guestbook: [
          {
            'uid': 'mock_user_5',
            'nickname': '혜원',
            'message': '오늘 빌드 에러 다 잡고 갑니다.',
            'time': DateTime.now()
                .subtract(const Duration(minutes: 30))
                .toIso8601String()
          },
          {
            'uid': 'mock_user_0',
            'nickname': '지은',
            'message': '반갑습니다! 코딩 50분 집중 화이팅해요.',
            'time': DateTime.now()
                .subtract(const Duration(minutes: 60))
                .toIso8601String()
          },
        ],
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
        minLevel: 1,
        bossName: '유튜브 마왕 📱',
        bossMaxHp: 1500,
        bossCurrentHp: 1200,
        bossRewardGems: 150,
      ),
      MoldoGroup(
        groupId: 'group_morning_miracle',
        groupName: '새벽 6시 미라클 모닝 ☀️',
        description: '아침 일찍 일어나 독서 및 공부 루틴을 형성하는 방입니다. 승인제 운영.',
        category: '공부',
        isApprovalRequired: true,
        inviteCode: 'AM0600',
        creatorUid: 'mock_user_1',
        members: ['mock_user_1', 'mock_user_4', 'mock_user_8'],
        waitingMembers: [],
        targetStudySeconds: 30 * 60,
        guestbook: [
          {
            'uid': 'mock_user_1',
            'nickname': '민수',
            'message': '지각하면 오늘 하루 반성하기!',
            'time': DateTime.now()
                .subtract(const Duration(hours: 4))
                .toIso8601String()
          },
        ],
        createdAt: DateTime.now().subtract(const Duration(days: 5)),
        minLevel: 2, // 2레벨 제한 가입 룰 적용 데모
        bossName: '침대 슬라임 🛌',
        bossMaxHp: 1000,
        bossCurrentHp: 950,
        bossRewardGems: 100,
      ),
      MoldoGroup(
        groupId: 'group_book_club',
        groupName: '인문학 책 읽기 방 📖',
        description: '하루 45분 독서 몰두. 한 줄 방명록으로 독서 노트를 공유해요.',
        category: '독서',
        isApprovalRequired: false,
        inviteCode: 'BOOK99',
        creatorUid: 'mock_user_2',
        members: ['mock_user_2', 'mock_user_7'],
        waitingMembers: [],
        targetStudySeconds: 45 * 60,
        guestbook: [],
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
        minLevel: 1,
        bossName: '인스타 골렘 📸',
        bossMaxHp: 800,
        bossCurrentHp: 420,
        bossRewardGems: 120,
      ),
    ]);
  }

  void _simulateActivity() {
    // 1. 개인 상태 시뮬레이션 (실시간 타이머 추가)
    for (int i = 0; i < _mockMates.length; i++) {
      var mate = _mockMates[i];
      if (mate.isFocusing) {
        int updatedMinutes = mate.todayFocusMinutes + _rand.nextInt(2) + 1;
        bool stillFocusing = _rand.nextDouble() > 0.12;

        if (stillFocusing) {
          // 간혹 목표 시간 초과 시뮬레이션
          DateTime? sessionStart = mate.currentSessionStartTime;
          int targetMin = mate.targetDurationMinutes;

          if (sessionStart != null && targetMin > 0) {
            final elapsed = DateTime.now().difference(sessionStart).inMinutes;
            if (elapsed >= targetMin && _rand.nextDouble() > 0.5) {
              // 50% 확률로 봇이 초과 집중을 유지함
            }
          }

          _mockMates[i] = mate.copyWith(
            todayFocusMinutes: updatedMinutes,
            isFocusing: true,
            reactionCount:
                mate.reactionCount + (_rand.nextDouble() > 0.85 ? 1 : 0),
          );
        } else {
          // 휴식 전환 시뮬레이션
          _mockMates[i] = mate.copyWith(
            isFocusing: false,
            timerState: 'breaking',
            targetDurationMinutes: 5 + _rand.nextInt(10), // 5~15분 휴식
            currentSessionStartTime: DateTime.now(),
          );
        }
      } else {
        // 대기/휴식 중인 멤버가 집중 시작
        if (_rand.nextDouble() > 0.85) {
          final targetStudyOptions = [25, 30, 45, 50, 60];
          final selectedTarget =
              targetStudyOptions[_rand.nextInt(targetStudyOptions.length)];

          // 20% 확률로 이미 집중을 시작해서 남은 시간이 좀 흘러간 상태로 설정
          final startedAgo = _rand.nextDouble() > 0.8
              ? Duration(minutes: _rand.nextInt(selectedTarget))
              : Duration.zero;

          _mockMates[i] = mate.copyWith(
            isFocusing: true,
            timerState: 'focusing',
            targetDurationMinutes: selectedTarget,
            currentSessionStartTime: DateTime.now().subtract(startedAgo),
            startTime: DateTime.now().subtract(startedAgo),
          );
        }
      }
    }

    // 2. 가상 멤버들의 실시간 몬스터 보스 타격 시뮬레이터 (35% 확률로 가짜 멤버가 보스를 타격함)
    if (_rand.nextDouble() > 0.65 && _mockGroups.isNotEmpty) {
      final targetGroupIndex = _rand.nextInt(_mockGroups.length);
      final group = _mockGroups[targetGroupIndex];
      final randomMembers =
          group.members.where((m) => m.startsWith('mock_user_')).toList();

      if (randomMembers.isNotEmpty && group.bossCurrentHp > 0) {
        final randomMemberUid =
            randomMembers[_rand.nextInt(randomMembers.length)];
        final _ = _mockMates.firstWhere((m) => m.uid == randomMemberUid);
        final damage = 20 + _rand.nextInt(40); // 20~60 데미지

        int nextHp = group.bossCurrentHp - damage;
        if (nextHp <= 0) {
          // 보스 격파
          _mockGroups[targetGroupIndex] = group.copyWith(bossCurrentHp: 0);
          // 가상 방명록에 클리어 축하 글 등록
          final updatedGuestbook =
              List<Map<String, dynamic>>.from(group.guestbook);
          updatedGuestbook.add({
            'uid': 'system',
            'nickname': '🚨 몰두 시스템',
            'message':
                '축하합니다! ${group.bossName} 격파 완료! 보상 💎 ${group.bossRewardGems} 획득!',
            'time': DateTime.now().toIso8601String(),
          });
          _mockGroups[targetGroupIndex] = _mockGroups[targetGroupIndex]
              .copyWith(guestbook: updatedGuestbook);
        } else {
          _mockGroups[targetGroupIndex] = group.copyWith(bossCurrentHp: nextHp);
        }

        _triggerGroupDetailUpdate(group.groupId);
      }
    }

    // 2.5 가상 멤버들의 출석체크 및 지각 벌금 시뮬레이터 (15% 확률)
    if (_rand.nextDouble() > 0.85 && _mockGroups.isNotEmpty) {
      final targetGroupIndex = _rand.nextInt(_mockGroups.length);
      final group = _mockGroups[targetGroupIndex];
      final randomMembers =
          group.members.where((m) => m.startsWith('mock_user_')).toList();

      if (randomMembers.isNotEmpty) {
        final randomMemberUid =
            randomMembers[_rand.nextInt(randomMembers.length)];

        if (!group.checkedInMembers.contains(randomMemberUid)) {
          final randomMate =
              _mockMates.firstWhere((m) => m.uid == randomMemberUid);
          final isLate = _rand.nextDouble() > 0.7; // 30% 확률로 지각 출석 시뮬레이션

          final updatedCheckedIn = List<String>.from(group.checkedInMembers)
            ..add(randomMemberUid);
          final updatedGuestbook =
              List<Map<String, dynamic>>.from(group.guestbook);

          final isMeetDay = isMeetDayToday(group.meetDays, DateTime.now());
          if (isLate && isMeetDay && group.meetTime != 'none') {
            updatedGuestbook.add({
              'uid': 'system',
              'nickname': '🚨 몰두 시스템',
              'message':
                  '${randomMate.nickname} 님이 약속 시각에 지각하여 벌금 💎${group.penaltyGems} 차감되었습니다. 😭',
              'time': DateTime.now().toIso8601String(),
            });
          } else {
            updatedGuestbook.add({
              'uid': 'system',
              'nickname': '🚨 몰두 시스템',
              'message':
                  '${randomMate.nickname} 님이 오늘 모임방에 출석 완료! 🌱 (출석 보상 💎5 지급)',
              'time': DateTime.now().toIso8601String(),
            });
          }

          _mockGroups[targetGroupIndex] = group.copyWith(
            checkedInMembers: updatedCheckedIn,
            guestbook: updatedGuestbook,
          );
          _triggerGroupDetailUpdate(group.groupId);
        }
      }
    }

    // 3. 가상 방명록 추가 시뮬레이터
    if (_rand.nextDouble() > 0.92 && _mockGroups.isNotEmpty) {
      final targetGroupIndex = _rand.nextInt(_mockGroups.length);
      final group = _mockGroups[targetGroupIndex];
      final randomMembers =
          group.members.where((m) => m.startsWith('mock_user_')).toList();
      if (randomMembers.isNotEmpty) {
        final randomMemberUid =
            randomMembers[_rand.nextInt(randomMembers.length)];
        final randomMate =
            _mockMates.firstWhere((m) => m.uid == randomMemberUid);
        final mockMessages = [
          '오늘 목표는 2시간 채우기!',
          '보스 물리치고 꼭 젬 받아요 다들 💥',
          '뽀모도로 타이머 시작합니당',
          '독서 몰입 완료! 머리가 맑아지네요 🌱',
          '오늘도 지각 안하고 출첵 완료!'
        ];

        final updatedGuestbook =
            List<Map<String, dynamic>>.from(group.guestbook);
        updatedGuestbook.add({
          'uid': randomMemberUid,
          'nickname': randomMate.nickname,
          'message': mockMessages[_rand.nextInt(mockMessages.length)],
          'time': DateTime.now().toIso8601String(),
        });

        _mockGroups[targetGroupIndex] =
            group.copyWith(guestbook: updatedGuestbook);
        _triggerGroupDetailUpdate(group.groupId);
      }
    }

    _broadcastLiveMates();
    _broadcastGroups();
  }

  void _triggerGroupDetailUpdate(String groupId) {
    if (_groupDetailControllers.containsKey(groupId) &&
        !_groupDetailControllers[groupId]!.isClosed) {
      final grp = _mockGroups.firstWhere((g) => g.groupId == groupId);
      _groupDetailControllers[groupId]!.add(grp);
    }
  }

  void _broadcastLiveMates() {
    if (!_liveMatesController.isClosed) {
      _liveMatesController.add(List.from(_mockMates));
    }
  }

  void _broadcastGroups() {
    if (!_groupsController.isClosed) {
      _groupsController.add(List.from(_mockGroups));
    }
  }

  @override
  Future<void> updateMyStatus(MateStatus myStatus) async {
    final index = _mockMates.indexWhere((m) => m.uid == myStatus.uid);
    if (index != -1) {
      final oldReaction = _mockMates[index].reactionCount;
      _mockMates[index] = myStatus.copyWith(reactionCount: oldReaction);
    } else {
      _mockMates.add(myStatus);
    }
    _broadcastLiveMates();
  }

  // --- 모임 관련 Mock 구현 ---

  @override
  Stream<List<MoldoGroup>> getGroupsStream({required String category}) {
    Future.microtask(() => _broadcastGroups());
    if (category == '전체') {
      return _groupsController.stream;
    } else {
      return _groupsController.stream
          .map((list) => list.where((g) => g.category == category).toList());
    }
  }

  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) {
    if (!_mockGroups.any((g) => g.groupId == groupId)) {
      return const Stream.empty();
    }
    final controller = _groupDetailControllers.putIfAbsent(
      groupId,
      () => StreamController<MoldoGroup>.broadcast(),
    );
    Future.microtask(() {
      if (controller.isClosed) return;
      final grp = _mockGroups.firstWhere((g) => g.groupId == groupId);
      controller.add(grp);
    });
    return controller.stream;
  }

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
      List<String> memberUids) {
    Future.microtask(_broadcastLiveMates);
    return _liveMatesController.stream.map((allMates) {
      return allMates.where((mate) => memberUids.contains(mate.uid)).toList();
    });
  }

  @override
  Future<String> createGroup(MoldoGroup group) async {
    _mockGroups.add(group);
    _broadcastGroups();
    return group.inviteCode;
  }

  @override
  Stream<List<MoldoGroup>> getMyGroupsStream(String uid) =>
      getGroupsStream(category: '전체').map(
        (groups) => groups
            .where((group) => group.members.contains(uid))
            .toList(growable: false),
      );

  @override
  Future<void> refreshGroups() async => _broadcastGroups();

  @override
  Future<void> syncGemGrants(String uid) async {}

  // 서버가 없으면 기기의 목록이 전부다.
  @override
  Future<void> syncOwnedItems(String uid) async {}

  @override
  Future<void> requestJoinGroup(String groupId, String uid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final grp = _mockGroups[index];
      final waiting = List<String>.from(grp.waitingMembers);
      if (!waiting.contains(uid)) {
        waiting.add(uid);
      }
      _mockGroups[index] = grp.copyWith(waitingMembers: waiting);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);

      Timer(const Duration(seconds: 4), () {
        approveMember(groupId, uid);
      });
    }
  }

  @override
  Future<bool> joinGroupByInviteCode(
      String groupId, String inviteCode, String uid) async {
    final index = _mockGroups.indexWhere((g) =>
        g.groupId == groupId && g.inviteCode == inviteCode.toUpperCase());
    if (index == -1) {
      return false;
    }
    final grp = _mockGroups[index];
    final membersList = List<String>.from(grp.members);
    if (!membersList.contains(uid)) {
      membersList.add(uid);
    }
    final waiting = List<String>.from(grp.waitingMembers)..remove(uid);

    _mockGroups[index] =
        grp.copyWith(members: membersList, waitingMembers: waiting);
    _broadcastGroups();
    _triggerGroupDetailUpdate(grp.groupId);
    return true;
  }

  @override
  Future<void> joinGroupDirectly(String groupId, String uid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final grp = _mockGroups[index];
      final membersList = List<String>.from(grp.members);
      if (!membersList.contains(uid)) {
        membersList.add(uid);
      }
      _mockGroups[index] = grp.copyWith(members: membersList);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> approveMember(String groupId, String targetUid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final grp = _mockGroups[index];
      final membersList = List<String>.from(grp.members);
      final waiting = List<String>.from(grp.waitingMembers);

      waiting.remove(targetUid);
      if (!membersList.contains(targetUid)) {
        membersList.add(targetUid);
      }

      _mockGroups[index] =
          grp.copyWith(members: membersList, waitingMembers: waiting);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> rejectMember(String groupId, String targetUid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final grp = _mockGroups[index];
      final waiting = List<String>.from(grp.waitingMembers);

      waiting.remove(targetUid);
      _mockGroups[index] = grp.copyWith(waitingMembers: waiting);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> postGuestbookMessage(
      String groupId, String uid, String nickname, String message) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final grp = _mockGroups[index];
      final updatedGuestbook = List<Map<String, dynamic>>.from(grp.guestbook);
      updatedGuestbook.add({
        'uid': uid,
        'nickname': nickname,
        'message': message,
        'time': DateTime.now().toIso8601String(),
      });
      _mockGroups[index] = grp.copyWith(guestbook: updatedGuestbook);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  // --- 게임 관련 Mock 구현 ---

  @override
  Future<void> attackBoss(
    String groupId,
    int damage,
    String uid, {
    String? settlementId,
  }) async {
    final attackKey = settlementId == null ? null : '$groupId|$settlementId';
    if (attackKey != null && _processedBossAttacks.contains(attackKey)) return;
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      if (attackKey != null) _processedBossAttacks.add(attackKey);
      final group = _mockGroups[index];
      int nextHp = group.bossCurrentHp - damage;
      if (nextHp <= 0) {
        // 격파 완료
        _mockGroups[index] = group.copyWith(bossCurrentHp: 0);
        final updatedGuestbook =
            List<Map<String, dynamic>>.from(group.guestbook);
        updatedGuestbook.add({
          'uid': 'system',
          'nickname': '🚨 몰두 시스템',
          'message':
              '축하합니다! ${group.bossName} 격파 완료! 보상 💎 ${group.bossRewardGems} 획득!',
          'time': DateTime.now().toIso8601String(),
        });
        _mockGroups[index] =
            _mockGroups[index].copyWith(guestbook: updatedGuestbook);

        // 젬 즉시 포상 지급
        await _rewardMe(group.bossRewardGems);
      } else {
        _mockGroups[index] = group.copyWith(bossCurrentHp: nextHp);
      }
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> resetBoss(String groupId) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final monsters = [
        '유튜브 마왕 📱',
        '침대 슬라임 🛌',
        '웹툰 정령 💻',
        '인스타 골렘 📸',
        '게으름 드래곤 🐉'
      ];
      final newBossName = monsters[_rand.nextInt(monsters.length)];
      final newMaxHp = 800 + _rand.nextInt(12) * 100;

      _mockGroups[index] = group.copyWith(
        bossName: newBossName,
        bossMaxHp: newMaxHp,
        bossCurrentHp: newMaxHp,
        bossRewardGems: 100 + _rand.nextInt(3) * 30,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  Future<void> _rewardMe(int gemsAmount) async {
    final myUid = currentUserUid;
    final box = await Hive.openBox('settings_$myUid');
    final currentGems = box.get('moldo_gems', defaultValue: 0) as int;
    await box.put('moldo_gems', currentGems + gemsAmount);
  }

  @override
  Future<void> checkInGroup(
    String groupId,
    String uid, {
    required bool isLate,
    String? attendanceDay,
  }) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      if (group.checkedInMembers.contains(uid)) return;

      final updatedCheckedIn = List<String>.from(group.checkedInMembers)
        ..add(uid);
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);

      final myUid = currentUserUid;
      final box = await Hive.openBox('settings_$myUid');
      final nickname =
          box.get('nickname', defaultValue: '나 (테스트 유저)') as String;
      final currentGems = box.get('moldo_gems', defaultValue: 0) as int;

      if (isLate) {
        final penalty = group.penaltyGems;
        await box.put('moldo_gems', max(0, currentGems - penalty));
        updatedGuestbook.add({
          'uid': 'system',
          'nickname': '🚨 몰두 시스템',
          'message': '$nickname 님이 모임에 지각하여 벌금 💎$penalty 차감되었습니다. 😭',
          'time': DateTime.now().toIso8601String(),
        });
      } else {
        // 서버의 check_in_group과 같은 기준이다.
        final hasReward =
            group.targetStudySeconds >= RewardEngine.minimumTargetSeconds;
        if (hasReward) await box.put('moldo_gems', currentGems + 5);
        updatedGuestbook.add({
          'uid': 'system',
          'nickname': '🚨 몰두 시스템',
          'message': '$nickname 님이 오늘 모임방에 출석 완료! 🌱'
              '${hasReward ? ' (출석 보상 💎5 지급)' : ''}',
          'time': DateTime.now().toIso8601String(),
        });
      }

      _mockGroups[index] = group.copyWith(
        checkedInMembers: updatedCheckedIn,
        guestbook: updatedGuestbook,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> leaveGroup(String groupId, String uid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final updatedMembers = List<String>.from(group.members)..remove(uid);
      _mockGroups[index] = group.copyWith(members: updatedMembers);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> delegateCreator(
      String groupId, String currentUid, String newCreatorUid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);

      final currentBox = await Hive.openBox('settings_$currentUid');
      final currentNickname =
          currentBox.get('nickname', defaultValue: '전 방장') as String;

      updatedGuestbook.add({
        'uid': 'system',
        'nickname': '🚨 몰두 시스템',
        'message': '모임장이 $currentNickname 님에서 새로운 메이트로 위임되었습니다. 👑',
        'time': DateTime.now().toIso8601String(),
      });

      _mockGroups[index] = group.copyWith(
        creatorUid: newCreatorUid,
        guestbook: updatedGuestbook,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    _mockGroups.removeWhere((g) => g.groupId == groupId);
    unawaited(_groupDetailControllers.remove(groupId)?.close());
    _broadcastGroups();
  }

  @override
  Future<void> updateGroupSettings(String groupId,
      {String? name,
      String? description,
      String? meetTime,
      int? penaltyGems,
      List<int>? meetDays,
      int? targetStudySeconds,
      List<String>? focusSchedules}) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      _mockGroups[index] = group.copyWith(
        groupName: name ?? group.groupName,
        description: description ?? group.description,
        meetTime: meetTime ?? group.meetTime,
        penaltyGems: penaltyGems ?? group.penaltyGems,
        meetDays: meetDays ?? group.meetDays,
        targetStudySeconds: targetStudySeconds ?? group.targetStudySeconds,
        focusSchedules: focusSchedules ?? group.focusSchedules,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> excuseMemberFromGroup(String groupId, String uid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      if (group.excusedMembers.contains(uid)) return;

      final updatedExcused = List<String>.from(group.excusedMembers)..add(uid);
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);

      final myUid = currentUserUid;
      final box = await Hive.openBox('settings_$myUid');
      final nickname =
          box.get('nickname', defaultValue: '나 (테스트 유저)') as String;

      updatedGuestbook.add({
        'uid': 'system',
        'nickname': '🚨 몰두 시스템',
        'message':
            '$nickname 메이트가 부득이한 사정으로 사전 불참을 신청했습니다. 오늘 지각 젬 차감이 면제됩니다. ✈️',
        'time': DateTime.now().toIso8601String(),
      });

      _mockGroups[index] = group.copyWith(
        excusedMembers: updatedExcused,
        guestbook: updatedGuestbook,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> reportGuestbookMessage(String groupId, String messageId) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);
      for (int i = 0; i < updatedGuestbook.length; i++) {
        final entry = updatedGuestbook[i];
        if ((entry['id'] ?? entry['time']) == messageId) {
          final count = updatedGuestbook[i]['reportCount'] ?? 0;
          updatedGuestbook[i]['reportCount'] = count + 1;
          break;
        }
      }
      _mockGroups[index] = group.copyWith(guestbook: updatedGuestbook);
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> kickMember(String groupId, String targetUid) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final updatedMembers = List<String>.from(group.members)
        ..remove(targetUid);
      final updatedKicked = List<String>.from(group.kickedMembers);
      if (!updatedKicked.contains(targetUid)) {
        updatedKicked.add(targetUid);
      }
      _mockGroups[index] = group.copyWith(
        members: updatedMembers,
        kickedMembers: updatedKicked,
      );
      _broadcastGroups();
      _triggerGroupDetailUpdate(groupId);
    }
  }

  @override
  Future<void> reportGameScore(
      String groupId, String uid, String gameId, int score) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final scores = Map<String, dynamic>.from(group.gameScores);
      final userScores = Map<String, dynamic>.from(scores[uid] ?? {});
      final currentBest = userScores[gameId] ?? 0;

      if (score > currentBest) {
        userScores[gameId] = score;
        scores[uid] = userScores;
        _mockGroups[index] = group.copyWith(gameScores: scores);
        _broadcastGroups();
        _triggerGroupDetailUpdate(groupId);
      }
    }
  }

  @override
  Future<void> updateUserProfile(
    String uid, {
    int? gems,
    int? exp,
    int? level,
    int? streak,
    String? lastSuccessDate,
    String? nickname,
    Map<String, String>? equippedAvatarItems,
  }) async {
    final box = await Hive.openBox('settings_$uid');
    if (gems != null) await box.put('moldo_gems', gems);
    if (exp != null) await box.put('garden_exp', exp);
    if (level != null) await box.put('garden_level', level);
    if (streak != null) await box.put('streak_count', streak);
    if (lastSuccessDate != null) {
      await box.put('last_success_date', lastSuccessDate);
    }
    if (nickname != null) await box.put('nickname', nickname);
    if (equippedAvatarItems != null) {
      await box.put('avatar_equipped_items_v1', equippedAvatarItems);
    }
    final mateIndex = _mockMates.indexWhere((mate) => mate.uid == uid);
    if (mateIndex != -1) {
      _mockMates[mateIndex] = _mockMates[mateIndex].copyWith(
        nickname: nickname,
        avatarLevel: level,
        equippedAvatar: equippedAvatarItems == null
            ? null
            : AvatarCatalog.decodeEquipped(equippedAvatarItems),
      );
      _broadcastLiveMates();
    }
  }

  @override
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    final box = await Hive.openBox('settings_$uid');
    return {
      'gems': box.get('moldo_gems', defaultValue: 0) as int,
      'exp': box.get('garden_exp', defaultValue: 0) as int,
      'level': box.get('garden_level', defaultValue: 1) as int,
      'streak': box.get('streak_count', defaultValue: 0) as int,
      'lastSuccessDate':
          box.get('last_success_date', defaultValue: '') as String,
      'nickname': box.get('nickname'),
      'avatarLevel': box.get('garden_level', defaultValue: 1) as int,
      'equippedAvatarItems': box.get(
        'avatar_equipped_items_v1',
        defaultValue: const <String, String>{},
      ),
    };
  }
}
