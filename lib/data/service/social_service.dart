import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/mock_social_service.dart';
import 'package:moldo/data/service/supabase_social_service.dart';

/// 환경과 로그인 여부에 따라 [SocialService] 구현체를 고른다.
class SocialServiceFactory {
  static final MockSocialService _mockService = MockSocialService();
  static SupabaseSocialService? _remoteService;

  static SocialService create() {
    if (isMockMode || currentAuthUser == null) {
      return _mockService;
    }
    return _remoteService ??= SupabaseSocialService();
  }
}

/// 사용자에게 보여 줄 수 있는 서버 오류.
class SocialException implements Exception {
  const SocialException(this.code, this.message);

  final String code;
  final String message;

  /// 다시 시도해도 결과가 같은 오류. 동기화 대기열에서 제거해도 된다.
  bool get isPermanent => const {
        'group_not_found',
        'not_member',
        'invalid_day',
        'banned',
      }.contains(code);

  @override
  String toString() => message;
}

abstract class SocialService {
  // 개인 상태
  Future<void> updateMyStatus(MateStatus status);

  // 모임 조회
  Stream<List<MoldoGroup>> getGroupsStream({required String category});
  Stream<List<MoldoGroup>> getMyGroupsStream(String uid);
  Stream<MoldoGroup> getGroupDetailStream(String groupId);
  Stream<List<MateStatus>> getGroupMembersStatusStream(List<String> memberUids);

  /// 열려 있는 모임 목록 스트림을 다시 불러온다.
  Future<void> refreshGroups();

  // 모임 가입과 관리
  /// 모임을 만들고 초대코드를 반환한다.
  Future<String> createGroup(MoldoGroup group);
  Future<void> requestJoinGroup(String groupId, String uid);
  Future<bool> joinGroupByInviteCode(
      String groupId, String inviteCode, String uid);
  Future<void> joinGroupDirectly(String groupId, String uid);
  Future<void> approveMember(String groupId, String targetUid);
  Future<void> rejectMember(String groupId, String targetUid);
  Future<void> kickMember(String groupId, String targetUid);
  Future<void> leaveGroup(String groupId, String uid);
  Future<void> delegateCreator(
      String groupId, String currentUid, String newCreatorUid);
  Future<void> deleteGroup(String groupId);
  Future<void> updateGroupSettings(String groupId,
      {String? name,
      String? description,
      String? meetTime,
      int? penaltyGems,
      List<int>? meetDays,
      int? targetStudySeconds,
      List<String>? focusSchedules});

  // 모임 활동
  Future<void> postGuestbookMessage(
      String groupId, String uid, String nickname, String message);
  Future<void> reportGuestbookMessage(String groupId, String messageId);
  Future<void> checkInGroup(
    String groupId,
    String uid, {
    required bool isLate,
    String? attendanceDay,
  });
  Future<void> excuseMemberFromGroup(String groupId, String uid);
  Future<void> attackBoss(
    String groupId,
    int damage,
    String uid, {
    String? settlementId,
  });
  Future<void> resetBoss(String groupId);
  Future<void> reportGameScore(
      String groupId, String uid, String gameId, int score);

  // 프로필과 젬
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

  /// 서버가 지급한 젬(출석, 보스 격파, 지각 벌금)을 로컬 잔액에 반영한다.
  Future<void> syncGemGrants(String uid);

  /// 산 장식과 테마를 계정과 맞춘다.
  Future<void> syncOwnedItems(String uid);
}
