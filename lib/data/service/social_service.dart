import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/garden/avatar_catalog.dart';

SetOptions profileSetOptions(Map<String, dynamic> updates) =>
    SetOptions(mergeFields: updates.keys.toList(growable: false));

/// 재사용 가능한 SocialService 팩토리.
/// 환경, Firebase 초기화 상태, 로그인 여부에 따라 적절한 구현체를 반환합니다.
class SocialServiceFactory {
  static final MockSocialService _mockService = MockSocialService();

  static SocialService create() {
    if (isMockMode || currentFirebaseUser == null) {
      return _mockService;
    }
    return FirebaseSocialService();
  }
}

abstract class SocialService {
  // 개인 상태
  Stream<List<MateStatus>> getLiveMatesStream({required String category});
  Stream<List<MateStatus>> getLeagueMatesStream(
      {required String category, required String myUid});
  Future<void> updateMyStatus(MateStatus status);
  Future<void> sendReaction(String targetUid);

  // 모임 관련
  Stream<List<MoldoGroup>> getGroupsStream({required String category});
  Stream<MoldoGroup> getGroupDetailStream(String groupId);
  Stream<List<MateStatus>> getGroupMembersStatusStream(List<String> memberUids);
  Future<void> createGroup(MoldoGroup group);
  Future<void> requestJoinGroup(String groupId, String uid);
  Future<bool> joinGroupByInviteCode(String inviteCode, String uid);
  Future<void> joinGroupDirectly(String groupId, String uid);
  Future<void> approveMember(String groupId, String targetUid);
  Future<void> rejectMember(String groupId, String targetUid);
  Future<void> postGuestbookMessage(
      String groupId, String uid, String nickname, String message);

  // 게임 관련 추가 계약
  Future<void> attackBoss(
    String groupId,
    int damage,
    String uid, {
    String? settlementId,
  });
  Future<void> resetBoss(String groupId);
  Future<void> rewardGroupMembers(String groupId, int gemsAmount);

  // 출석체크 및 탈퇴 계약 [NEW]
  Future<void> checkInGroup(
    String groupId,
    String uid, {
    required bool isLate,
    String? attendanceDay,
  });
  Future<void> leaveGroup(String groupId, String uid);

  // 방장 위임 및 방 삭제 계약 [NEW]
  Future<void> delegateCreator(
      String groupId, String currentUid, String newCreatorUid);
  Future<void> deleteGroup(String groupId);

  // 모임 설정 변경 및 사전 불참 계약 [NEW]
  Future<void> updateGroupSettings(String groupId,
      {String? name,
      String? description,
      String? meetTime,
      int? penaltyGems,
      List<int>? meetDays,
      int? targetStudySeconds,
      List<String>? focusSchedules});
  Future<void> excuseMemberFromGroup(String groupId, String uid);

  // 신고 및 강퇴 계약 [NEW]
  Future<void> reportGuestbookMessage(String groupId, String messageTime);
  Future<void> kickMember(String groupId, String targetUid);

  // 미니게임 점수 등록 계약 [NEW]
  Future<void> reportGameScore(
      String groupId, String uid, String gameId, int score);

  // 유저 프로필 서버 권위 SSOT 연동 계약 [NEW]
  Future<void> updateUserProfile(
    String uid, {
    int? gems,
    int? exp,
    int? level,
    int? streak,
    String? lastSuccessDate,
    String? nickname,
    Map<String, String>? equippedAvatarItems,
  });
  Future<Map<String, dynamic>?> getUserProfile(String uid);
  Future<void> migrateLocalDataToServer(
      String uid, Map<String, dynamic> localData);
}

/// ===========================================================================
/// 1. Firebase Firestore 실시간 연동 구현체
/// ===========================================================================
class FirebaseSocialService implements SocialService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _matesCol = 'mates';
  final String _groupsCol = 'groups';

  @override
  Stream<List<MateStatus>> getLiveMatesStream({required String category}) {
    Query query = _firestore.collection(_matesCol);
    if (category != '전체') {
      query = query.where('category', isEqualTo: category);
    }
    final twoHoursAgo = DateTime.now().subtract(const Duration(hours: 2));
    return query.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return MateStatus.fromMap(doc.data() as Map<String, dynamic>);
      }).where((mate) {
        return mate.startTime.isAfter(twoHoursAgo) || mate.isFocusing;
      }).toList();
    });
  }

  @override
  Stream<List<MateStatus>> getLeagueMatesStream(
      {required String category, required String myUid}) {
    Query query = _firestore.collection(_matesCol);
    if (category != '전체') {
      query = query.where('category', isEqualTo: category);
    }
    return query.limit(10).snapshots().map((snapshot) {
      final mates = snapshot.docs.map((doc) {
        return MateStatus.fromMap(doc.data() as Map<String, dynamic>);
      }).toList();
      mates.sort((a, b) => b.todayFocusMinutes.compareTo(a.todayFocusMinutes));
      return mates;
    });
  }

  @override
  Future<void> updateMyStatus(MateStatus status) async {
    await _firestore.collection(_matesCol).doc(status.uid).set(
          status.toMap(),
          SetOptions(merge: true),
        );
  }

  @override
  Future<void> sendReaction(String targetUid) async {
    await _firestore.collection(_matesCol).doc(targetUid).update({
      'reactionCount': FieldValue.increment(1),
    });
  }

  @override
  Stream<List<MoldoGroup>> getGroupsStream({required String category}) {
    Query query = _firestore.collection(_groupsCol);
    if (category != '전체') {
      query = query.where('category', isEqualTo: category);
    }
    return query.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return MoldoGroup.fromMap(doc.data() as Map<String, dynamic>);
      }).toList();
    });
  }

  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) {
    return _firestore
        .collection(_groupsCol)
        .doc(groupId)
        .snapshots()
        .map((doc) {
      return MoldoGroup.fromMap(doc.data() as Map<String, dynamic>);
    });
  }

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
      List<String> memberUids) {
    if (memberUids.isEmpty) {
      return Stream.value([]);
    }
    final chunks = <List<String>>[];
    for (var i = 0; i < memberUids.length; i += 10) {
      chunks.add(memberUids.sublist(
          i, i + 10 > memberUids.length ? memberUids.length : i + 10));
    }

    return _firestore
        .collection(_matesCol)
        .where('uid', whereIn: chunks.first)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return MateStatus.fromMap(doc.data());
      }).toList();
    });
  }

  @override
  Future<void> createGroup(MoldoGroup group) async {
    await _firestore
        .collection(_groupsCol)
        .doc(group.groupId)
        .set(group.toMap());
  }

  @override
  Future<void> requestJoinGroup(String groupId, String uid) async {
    await _firestore.collection(_groupsCol).doc(groupId).update({
      'waitingMembers': FieldValue.arrayUnion([uid]),
    });
  }

  @override
  Future<bool> joinGroupByInviteCode(String inviteCode, String uid) async {
    final query = await _firestore
        .collection(_groupsCol)
        .where('inviteCode', isEqualTo: inviteCode.toUpperCase())
        .limit(1)
        .get();
    if (query.docs.isEmpty) {
      return false;
    }
    final doc = query.docs.first;
    await doc.reference.update({
      'members': FieldValue.arrayUnion([uid]),
      'waitingMembers': FieldValue.arrayRemove([uid]),
    });
    return true;
  }

  @override
  Future<void> joinGroupDirectly(String groupId, String uid) async {
    await _firestore.collection(_groupsCol).doc(groupId).update({
      'members': FieldValue.arrayUnion([uid]),
    });
  }

  @override
  Future<void> approveMember(String groupId, String targetUid) async {
    await _firestore.collection(_groupsCol).doc(groupId).update({
      'members': FieldValue.arrayUnion([targetUid]),
      'waitingMembers': FieldValue.arrayRemove([targetUid]),
    });
  }

  @override
  Future<void> rejectMember(String groupId, String targetUid) async {
    await _firestore.collection(_groupsCol).doc(groupId).update({
      'waitingMembers': FieldValue.arrayRemove([targetUid]),
    });
  }

  @override
  Future<void> postGuestbookMessage(
      String groupId, String uid, String nickname, String message) async {
    final entry = {
      'uid': uid,
      'nickname': nickname,
      'message': message,
      'time': DateTime.now().toIso8601String(),
    };
    await _firestore.collection(_groupsCol).doc(groupId).update({
      'guestbook': FieldValue.arrayUnion([entry]),
    });
  }

  // --- 게임 관련 추가 구현 (Firebase) ---

  @override
  Future<void> attackBoss(
    String groupId,
    int damage,
    String uid, {
    String? settlementId,
  }) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    bool bossDefeated = false;
    int rewardGems = 0;
    String bossName = '';
    List<String> rewardedMembers = const [];

    await _firestore.runTransaction((transaction) async {
      final attackRef = settlementId == null
          ? null
          : docRef.collection('attackLedger').doc(settlementId);
      if (attackRef != null) {
        final attackSnapshot = await transaction.get(attackRef);
        if (attackSnapshot.exists) {
          final data = attackSnapshot.data();
          bossDefeated = data?['bossDefeated'] as bool? ?? false;
          rewardGems = data?['rewardGems'] as int? ?? 0;
          bossName = data?['bossName'] as String? ?? '';
          rewardedMembers =
              List<String>.from(data?['rewardedMembers'] as Iterable? ?? []);
          return;
        }
      }
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      bossName = group.bossName;
      rewardGems = group.bossRewardGems;
      final nextHp = max(0, group.bossCurrentHp - damage);
      bossDefeated = group.bossCurrentHp > 0 && nextHp == 0;

      DocumentSnapshot<Map<String, dynamic>>? rewardSnapshot;
      final userSnapshots = <DocumentReference<Map<String, dynamic>>,
          DocumentSnapshot<Map<String, dynamic>>>{};
      DocumentReference<Map<String, dynamic>>? rewardRef;
      if (bossDefeated) {
        rewardRef = docRef.collection('rewardLedger').doc(
              'boss_clear_${group.bossSpawnId.isEmpty ? bossName : group.bossSpawnId}',
            );
        rewardSnapshot = await transaction.get(rewardRef);
        if (!rewardSnapshot.exists) {
          rewardedMembers = group.members;
          for (final memberUid in rewardedMembers) {
            final userRef = _firestore.collection('users').doc(memberUid);
            userSnapshots[userRef] = await transaction.get(userRef);
          }
        }
      }

      transaction.update(docRef, {'bossCurrentHp': nextHp});
      if (attackRef != null) {
        transaction.set(attackRef, {
          'damage': damage,
          'uid': uid,
          'bossDefeated': bossDefeated,
          'bossName': bossName,
          'rewardGems': rewardGems,
          'rewardedMembers': rewardedMembers,
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
      if (rewardRef != null && rewardSnapshot?.exists == false) {
        transaction.set(rewardRef, {
          'rewardDistributed': true,
          'distributedAt': DateTime.now().toIso8601String(),
        });
        for (final entry in userSnapshots.entries) {
          final currentGems = entry.value.data()?['gems'] as int? ?? 0;
          transaction.set(
              entry.key,
              {
                'gems': currentGems + rewardGems,
              },
              SetOptions(merge: true));
        }
      }
    });

    final myUid = currentUserUid;
    if (settlementId != null) {
      final ledger = await docRef
          .collection('attackLedger')
          .orderBy('createdAt', descending: true)
          .limit(550)
          .get();
      if (ledger.docs.length > 500) {
        final batch = _firestore.batch();
        for (final expired in ledger.docs.skip(500)) {
          batch.delete(expired.reference);
        }
        await batch.commit();
      }
    }
    if (bossDefeated && rewardedMembers.contains(myUid)) {
      final box = await Hive.openBox('settings_$myUid');
      final localLedgerKey =
          'boss_reward_local_${groupId}_${settlementId ?? bossName}';
      if (box.get(localLedgerKey, defaultValue: false) != true) {
        final localGems = box.get('moldo_gems', defaultValue: 0) as int;
        await box.putAll({
          'moldo_gems': localGems + rewardGems,
          localLedgerKey: true,
        });
      }
      final prefix = 'boss_reward_local_${groupId}_';
      final localLedgerKeys = box.keys
          .whereType<String>()
          .where((key) => key.startsWith(prefix))
          .toList()
        ..sort();
      for (final expired in localLedgerKeys.take(
        max(0, localLedgerKeys.length - 500),
      )) {
        await box.delete(expired);
      }
    }
  }

  @override
  Future<void> resetBoss(String groupId) async {
    final monsters = [
      '유튜브 마왕 📱',
      '침대 슬라임 🛌',
      '웹툰 정령 💻',
      '인스타 골렘 📸',
      '게으름 드래곤 🐉'
    ];
    final rand = Random();
    final newBossName = monsters[rand.nextInt(monsters.length)];
    final newMaxHp = 1000 + rand.nextInt(10) * 100;

    await _firestore.collection(_groupsCol).doc(groupId).update({
      'bossName': newBossName,
      'bossMaxHp': newMaxHp,
      'bossCurrentHp': newMaxHp,
      'bossRewardGems': 100 + rand.nextInt(3) * 50,
      'bossSpawnId': DateTime.now().microsecondsSinceEpoch.toString(),
    });
  }

  @override
  Future<void> rewardGroupMembers(String groupId, int gemsAmount) async {
    final groupDoc = await _firestore.collection(_groupsCol).doc(groupId).get();
    if (!groupDoc.exists) return;
    final group = MoldoGroup.fromMap(groupDoc.data() as Map<String, dynamic>);

    // Firestore 트랜잭션으로 각 멤버들의 젬 증가
    for (final memberUid in group.members) {
      final userDocRef = _firestore.collection('users').doc(memberUid);
      await _firestore.runTransaction((transaction) async {
        final userSnapshot = await transaction.get(userDocRef);
        int currentGems = 0;
        if (userSnapshot.exists) {
          currentGems = userSnapshot.data()?['gems'] ?? 0;
        }
        transaction.set(
            userDocRef,
            {
              'gems': currentGems + gemsAmount,
            },
            SetOptions(merge: true));
      });
    }

    // 내 로컬 젬도 싱크
    final myUid = currentUserUid;
    if (group.members.contains(myUid)) {
      final box = await Hive.openBox('settings_$myUid');
      final localGems = box.get('moldo_gems', defaultValue: 0) as int;
      await box.put('moldo_gems', localGems + gemsAmount);
    }
  }

  @override
  Future<void> checkInGroup(
    String groupId,
    String uid, {
    required bool isLate,
    String? attendanceDay,
  }) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    final userBox = await Hive.openBox('settings_$uid');
    final nickname = userBox.get('nickname', defaultValue: '몰두 메이트') as String;

    final today =
        attendanceDay ?? DateTime.now().toIso8601String().substring(0, 10);
    final serverGems =
        await _firestore.runTransaction<int>((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        throw FirebaseException(
            plugin: 'cloud_firestore', message: '모임을 찾을 수 없습니다.');
      }
      final rawGroup = snapshot.data() as Map<String, dynamic>;
      final group = MoldoGroup.fromMap(rawGroup);
      if (!group.members.contains(uid)) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          message: '모임 멤버만 출석할 수 있습니다.',
        );
      }
      final attendanceRef = docRef
          .collection('attendanceUsers')
          .doc(uid)
          .collection('days')
          .doc(today);
      final attendanceSnapshot = await transaction.get(attendanceRef);
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);
      final userDocRef = _firestore.collection('users').doc(uid);
      final userSnapshot = await transaction.get(userDocRef);
      var userGems = userSnapshot.data()?['gems'] as int? ?? 0;
      if (attendanceSnapshot.exists) {
        return userGems;
      }
      final currentStateDay = rawGroup['checkedInDate'] as String? ?? '';
      final legacyCheckedIn =
          List<String>.from(rawGroup['checkedInMembers'] ?? const []);
      if (currentStateDay == today && legacyCheckedIn.contains(uid)) {
        transaction.set(attendanceRef, {
          'uid': uid,
          'attendanceDay': today,
          'isLate': isLate,
          'migrated': true,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return userGems;
      }

      if (isLate) {
        userGems = max(0, userGems - group.penaltyGems);
      } else {
        userGems += 5;
      }

      transaction.set(attendanceRef, {
        'uid': uid,
        'attendanceDay': today,
        'isLate': isLate,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (today.compareTo(currentStateDay) >= 0) {
        final checkedInForDay = currentStateDay == today
            ? List<String>.from(rawGroup['checkedInMembers'] ?? const [])
            : <String>[];
        if (!checkedInForDay.contains(uid)) checkedInForDay.add(uid);
        updatedGuestbook.add({
          'uid': 'system',
          'nickname': '🚨 몰두 시스템',
          'message': isLate
              ? '$nickname 님이 모임에 지각하여 벌금 💎${group.penaltyGems} 차감되었습니다. 😭'
              : '$nickname 님이 오늘 모임방에 출석 완료! 🌱 (출석 보상 💎5 지급)',
          'time': DateTime.now().toIso8601String(),
        });
        transaction.update(docRef, {
          'checkedInMembers': checkedInForDay,
          'checkedInDate': today,
          'guestbook': updatedGuestbook,
        });
      }

      transaction.set(
          userDocRef,
          {
            'gems': userGems,
          },
          SetOptions(merge: true));
      return userGems;
    });

    final attendanceLedger = await docRef
        .collection('attendanceUsers')
        .doc(uid)
        .collection('days')
        .orderBy('attendanceDay', descending: true)
        .limit(450)
        .get();
    if (attendanceLedger.docs.length > 400) {
      final batch = _firestore.batch();
      for (final expired in attendanceLedger.docs.skip(400)) {
        batch.delete(expired.reference);
      }
      await batch.commit();
    }
    await userBox.put('moldo_gems', serverGems);
  }

  @override
  Future<void> leaveGroup(String groupId, String uid) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      final updatedMembers = List<String>.from(group.members)..remove(uid);

      transaction.update(docRef, {
        'members': updatedMembers,
      });
    });
  }

  @override
  Future<void> delegateCreator(
      String groupId, String currentUid, String newCreatorUid) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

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

      transaction.update(docRef, {
        'creatorUid': newCreatorUid,
        'guestbook': updatedGuestbook,
      });
    });
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    await _firestore.collection(_groupsCol).doc(groupId).delete();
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
    final Map<String, dynamic> updates = {};
    if (name != null) updates['groupName'] = name;
    if (description != null) updates['description'] = description;
    if (meetTime != null) updates['meetTime'] = meetTime;
    if (penaltyGems != null) updates['penaltyGems'] = penaltyGems;
    if (meetDays != null) updates['meetDays'] = meetDays;
    if (targetStudySeconds != null) {
      updates['targetStudySeconds'] = targetStudySeconds;
    }
    if (focusSchedules != null) updates['focusSchedules'] = focusSchedules;

    if (updates.isNotEmpty) {
      await _firestore.collection(_groupsCol).doc(groupId).update(updates);
    }
  }

  @override
  Future<void> excuseMemberFromGroup(String groupId, String uid) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    final userBox = await Hive.openBox('settings_$uid');
    final nickname = userBox.get('nickname', defaultValue: '몰두 메이트') as String;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        throw FirebaseException(
            plugin: 'cloud_firestore', message: '모임을 찾을 수 없습니다.');
      }
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      if (group.excusedMembers.contains(uid)) return; // 이미 등록됨

      final updatedExcused = List<String>.from(group.excusedMembers)..add(uid);
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);

      updatedGuestbook.add({
        'uid': 'system',
        'nickname': '🚨 몰두 시스템',
        'message':
            '$nickname 메이트가 부득이한 사정으로 사전 불참을 신청했습니다. 오늘 지각 젬 차감이 면제됩니다. ✈️',
        'time': DateTime.now().toIso8601String(),
      });

      transaction.update(docRef, {
        'excusedMembers': updatedExcused,
        'excusedDate': DateTime.now().toIso8601String().substring(0, 10),
        'guestbook': updatedGuestbook,
      });
    });
  }

  @override
  Future<void> reportGuestbookMessage(
      String groupId, String messageTime) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);
      for (int i = 0; i < updatedGuestbook.length; i++) {
        if (updatedGuestbook[i]['time'] == messageTime) {
          final count = updatedGuestbook[i]['reportCount'] ?? 0;
          updatedGuestbook[i]['reportCount'] = count + 1;
          break;
        }
      }

      transaction.update(docRef, {
        'guestbook': updatedGuestbook,
      });
    });
  }

  @override
  Future<void> kickMember(String groupId, String targetUid) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      final updatedMembers = List<String>.from(group.members)
        ..remove(targetUid);
      final updatedKicked = List<String>.from(group.kickedMembers);
      if (!updatedKicked.contains(targetUid)) {
        updatedKicked.add(targetUid);
      }

      transaction.update(docRef, {
        'members': updatedMembers,
        'kickedMembers': updatedKicked,
      });
    });
  }

  @override
  Future<void> reportGameScore(
      String groupId, String uid, String gameId, int score) async {
    final docRef = _firestore.collection(_groupsCol).doc(groupId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final group = MoldoGroup.fromMap(snapshot.data() as Map<String, dynamic>);

      final scores = Map<String, dynamic>.from(group.gameScores);
      final userScores = Map<String, dynamic>.from(scores[uid] ?? {});
      final currentBest = userScores[gameId] ?? 0;

      if (score > currentBest) {
        userScores[gameId] = score;
        scores[uid] = userScores;
        transaction.update(docRef, {
          'gameScores': scores,
        });
      }
    });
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
    final userUpdates = <String, dynamic>{};
    if (gems != null) userUpdates['gems'] = gems;
    if (exp != null) userUpdates['exp'] = exp;
    if (level != null) userUpdates['level'] = level;
    if (streak != null) userUpdates['streak'] = streak;
    if (lastSuccessDate != null) {
      userUpdates['lastSuccessDate'] = lastSuccessDate;
    }
    if (nickname != null) userUpdates['nickname'] = nickname;
    if (equippedAvatarItems != null) {
      userUpdates['equippedAvatarItems'] = equippedAvatarItems;
    }

    final mateUpdates = <String, dynamic>{'uid': uid};
    if (nickname != null) mateUpdates['nickname'] = nickname;
    if (level != null) mateUpdates['avatarLevel'] = level;
    if (equippedAvatarItems != null) {
      mateUpdates['equippedAvatarItems'] = equippedAvatarItems;
    }

    if (userUpdates.isEmpty) return;
    final batch = _firestore.batch();
    batch.set(
      _firestore.collection('users').doc(uid),
      userUpdates,
      profileSetOptions(userUpdates),
    );
    if (mateUpdates.length > 1) {
      batch.set(
        _firestore.collection(_matesCol).doc(uid),
        mateUpdates,
        profileSetOptions(mateUpdates),
      );
    }
    await batch.commit();
  }

  @override
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();
    return doc.data();
  }

  @override
  Future<void> migrateLocalDataToServer(
      String uid, Map<String, dynamic> localData) async {
    final userRef = _firestore.collection('users').doc(uid);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null && data['migratedFromLocalV1'] == true) {
          // 이미 마이그레이션 완료됨
          return;
        }
      }

      int gems = localData['gems'] ?? 0;
      int exp = localData['exp'] ?? 0;
      int level = localData['level'] ?? 1;
      int streak = localData['streak'] ?? 0;
      String lastSuccessDate = localData['lastSuccessDate'] ?? '';

      if (snapshot.exists) {
        final serverGems = snapshot.data()?['gems'] ?? 0;
        final serverExp = snapshot.data()?['exp'] ?? 0;
        final serverLevel = snapshot.data()?['level'] ?? 1;
        final serverStreak = snapshot.data()?['streak'] ?? 0;

        gems = max(gems, serverGems);
        exp = max(exp, serverExp);
        level = max(level, serverLevel);
        streak = max(streak, serverStreak);

        final serverLastSuccess = snapshot.data()?['lastSuccessDate'] ?? '';
        if (serverLastSuccess.isNotEmpty) {
          lastSuccessDate = serverLastSuccess;
        }
      }

      transaction.set(
          userRef,
          {
            'gems': gems,
            'exp': exp,
            'level': level,
            'streak': streak,
            'lastSuccessDate': lastSuccessDate,
            'migratedFromLocalV1': true,
          },
          SetOptions(merge: true));
    });
  }
}

/// ===========================================================================
/// 2. 가상 모각코 및 승인/게임 시뮬레이션 지원 Mock 구현체
/// ===========================================================================
class MockSocialService implements SocialService {
  final List<MateStatus> _mockMates = [];
  final List<MoldoGroup> _mockGroups = [];

  final StreamController<List<MateStatus>> _liveMatesController =
      StreamController<List<MateStatus>>.broadcast();
  final StreamController<List<MateStatus>> _leagueMatesController =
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
    _broadcastLeagueMates();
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

  void _broadcastLeagueMates() {
    if (!_leagueMatesController.isClosed) {
      final sortedMates = List<MateStatus>.from(_mockMates);
      sortedMates
          .sort((a, b) => b.todayFocusMinutes.compareTo(a.todayFocusMinutes));
      _leagueMatesController.add(sortedMates);
    }
  }

  void _broadcastGroups() {
    if (!_groupsController.isClosed) {
      _groupsController.add(List.from(_mockGroups));
    }
  }

  @override
  Stream<List<MateStatus>> getLiveMatesStream({required String category}) {
    Future.microtask(() => _broadcastLiveMates());
    if (category == '전체') {
      return _liveMatesController.stream;
    } else {
      return _liveMatesController.stream
          .map((list) => list.where((m) => m.category == category).toList());
    }
  }

  @override
  Stream<List<MateStatus>> getLeagueMatesStream(
      {required String category, required String myUid}) {
    Future.microtask(() => _broadcastLeagueMates());
    return _leagueMatesController.stream.map((list) {
      if (category == '전체') {
        return list;
      } else {
        return list
            .where((m) => m.category == category || m.uid == myUid)
            .toList();
      }
    });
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
    _broadcastLeagueMates();
  }

  @override
  Future<void> sendReaction(String targetUid) async {
    final index = _mockMates.indexWhere((m) => m.uid == targetUid);
    if (index != -1) {
      _mockMates[index] = _mockMates[index].copyWith(
        reactionCount: _mockMates[index].reactionCount + 1,
      );
    }
    _broadcastLiveMates();
    _broadcastLeagueMates();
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
    if (!_groupDetailControllers.containsKey(groupId)) {
      _groupDetailControllers[groupId] =
          StreamController<MoldoGroup>.broadcast();
    }
    Future.microtask(() {
      final grp = _mockGroups.firstWhere((g) => g.groupId == groupId);
      _groupDetailControllers[groupId]!.add(grp);
    });
    return _groupDetailControllers[groupId]!.stream;
  }

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
      List<String> memberUids) {
    return _liveMatesController.stream.map((allMates) {
      return allMates.where((mate) => memberUids.contains(mate.uid)).toList();
    });
  }

  @override
  Future<void> createGroup(MoldoGroup group) async {
    _mockGroups.add(group);
    _broadcastGroups();
  }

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
  Future<bool> joinGroupByInviteCode(String inviteCode, String uid) async {
    final index =
        _mockGroups.indexWhere((g) => g.inviteCode == inviteCode.toUpperCase());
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
        await rewardGroupMembers(groupId, group.bossRewardGems);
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

  @override
  Future<void> rewardGroupMembers(String groupId, int gemsAmount) async {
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
        await box.put('moldo_gems', currentGems + 5);
        updatedGuestbook.add({
          'uid': 'system',
          'nickname': '🚨 몰두 시스템',
          'message': '$nickname 님이 오늘 모임방에 출석 완료! 🌱 (출석 보상 💎5 지급)',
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
    _broadcastGroups();
    _triggerGroupDetailUpdate(groupId);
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
  Future<void> reportGuestbookMessage(
      String groupId, String messageTime) async {
    final index = _mockGroups.indexWhere((g) => g.groupId == groupId);
    if (index != -1) {
      final group = _mockGroups[index];
      final updatedGuestbook = List<Map<String, dynamic>>.from(group.guestbook);
      for (int i = 0; i < updatedGuestbook.length; i++) {
        if (updatedGuestbook[i]['time'] == messageTime) {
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
      _broadcastLeagueMates();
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

  @override
  Future<void> migrateLocalDataToServer(
      String uid, Map<String, dynamic> localData) async {}
}
