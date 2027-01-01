import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/data/service/gem_grant_sync.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Unsubscribe = Future<void> Function();

/// Supabase 호출을 감싼 얇은 경계. 테스트에서는 가짜 구현으로 바꾼다.
abstract interface class SocialBackend {
  String? get currentUid;
  Future<dynamic> rpc(String function, Map<String, dynamic> params);
  Future<List<Map<String, dynamic>>> fetchMates(List<String> uids);
  Unsubscribe watchGroup(String groupId, VoidCallback onChange);
  Unsubscribe watchMates(List<String> uids, VoidCallback onChange);

  /// 서버가 적어 둔 알림을 보내게 한다.
  Future<void> sendPush();
}

class SupabaseSocialBackend implements SocialBackend {
  SupabaseClient get _client => Supabase.instance.client;
  int _channelSequence = 0;

  @override
  String? get currentUid => _client.auth.currentUser?.id;

  @override
  Future<dynamic> rpc(String function, Map<String, dynamic> params) =>
      _client.rpc<dynamic>(function, params: params);

  @override
  Future<List<Map<String, dynamic>>> fetchMates(List<String> uids) =>
      _client.from('mates').select().inFilter('uid', uids);

  @override
  Unsubscribe watchGroup(String groupId, VoidCallback onChange) => _watch(
        table: 'groups',
        event: PostgresChangeEvent.update,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: groupId,
        ),
        onChange: onChange,
      );

  @override
  Unsubscribe watchMates(List<String> uids, VoidCallback onChange) => _watch(
        table: 'mates',
        event: PostgresChangeEvent.all,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.inFilter,
          column: 'uid',
          // Realtime의 in 필터는 값을 100개까지 받는다.
          value: uids.take(100).toList(growable: false),
        ),
        onChange: onChange,
      );

  @override
  Future<void> sendPush() => _client.functions.invoke('send-push');

  Unsubscribe _watch({
    required String table,
    required PostgresChangeEvent event,
    required PostgresChangeFilter filter,
    required VoidCallback onChange,
  }) {
    final channel = _client.channel('moldo:$table:${_channelSequence++}');
    channel
        .onPostgresChanges(
      event: event,
      schema: 'public',
      table: table,
      filter: filter,
      callback: (_) => onChange(),
    )
        .subscribe((status, error) {
      // 연결(재연결)되는 사이에 놓친 변경을 다시 읽는다.
      if (status == RealtimeSubscribeStatus.subscribed) onChange();
      if (error != null) debugPrint('[Realtime] $table 구독 오류: $error');
    });
    return () => _client.removeChannel(channel);
  }
}

class SupabaseSocialService implements SocialService {
  SupabaseSocialService({
    SocialBackend? backend,
    this.pollInterval = const Duration(seconds: 60),
  }) : _backend = backend ?? SupabaseSocialBackend();

  static const _timeout = Duration(seconds: 10);
  static const _debounce = Duration(milliseconds: 200);

  final SocialBackend _backend;

  /// 실시간 연결이 끊겨도 모임방이 갱신되도록 주기적으로 다시 읽는다.
  final Duration pollInterval;

  final _groupListChanges = StreamController<void>.broadcast();
  final _meetSchedules = <String, String>{};
  Future<void> _grantTail = Future.value();
  Future<void> _profileTail = Future.value();

  // 프로필 RPC는 uid 인자 대신 현재 로그인한 계정을 사용한다.
  void _checkProfileUser(String uid) {
    if (_backend.currentUid != uid) {
      throw const SocialException('account_changed', '로그인 계정이 바뀌었어요.');
    }
  }

  /// [uid]의 일을 여러 번에 나눠 보낼 때, 그사이 계정이 바뀌면 멈춘다.
  ItemCall _callAs(String uid) => (function, params) {
        _checkProfileUser(uid);
        return _call(function, params);
      };

  Future<dynamic> _call(
    String function, [
    Map<String, dynamic> params = const {},
  ]) async {
    try {
      return await _backend.rpc(function, params).timeout(_timeout);
    } on Object catch (error) {
      throw toSocialException(error);
    }
  }

  // --- 조회 ---

  Stream<T> _liveQuery<T>(
    Future<T> Function() load, {
    Unsubscribe Function(VoidCallback onChange)? watch,
    Duration? poll,
  }) {
    late final StreamController<T> controller;
    Unsubscribe? unsubscribe;
    Timer? debounceTimer;
    Timer? pollTimer;
    var loading = false;
    var dirty = false;
    var hasValue = false;

    Future<void> refresh() async {
      if (loading) {
        dirty = true;
        return;
      }
      loading = true;
      do {
        dirty = false;
        try {
          final value = await load();
          if (controller.isClosed) return;
          hasValue = true;
          controller.add(value);
        } on Object catch (error, stackTrace) {
          if (controller.isClosed) return;
          final wrapped = toSocialException(error);
          // 이미 보여 준 내용이 있으면 일시적인 오류로 화면을 비우지 않는다.
          if (!hasValue || wrapped.isPermanent) {
            controller.addError(wrapped, stackTrace);
          }
        }
      } while (dirty);
      loading = false;
    }

    controller = StreamController<T>(
      onListen: () {
        unawaited(refresh());
        unsubscribe = watch?.call(() {
          debounceTimer?.cancel();
          debounceTimer = Timer(_debounce, () => unawaited(refresh()));
        });
        if (poll != null) {
          pollTimer = Timer.periodic(poll, (_) => unawaited(refresh()));
        }
      },
      onCancel: () async {
        debounceTimer?.cancel();
        pollTimer?.cancel();
        unawaited(controller.close());
        await unsubscribe?.call();
      },
    );
    return controller.stream;
  }

  Unsubscribe _watchGroupList(VoidCallback onChange) =>
      _groupListChanges.stream.listen((_) => onChange()).cancel;

  List<MoldoGroup> _parseGroups(dynamic value) => [
        for (final item in value as List)
          MoldoGroup.fromMap(Map<String, dynamic>.from(item as Map)),
      ];

  @override
  Stream<List<MoldoGroup>> getGroupsStream({required String category}) =>
      _liveQuery(
        () async => _parseGroups(await _call('list_groups', {
          'p_category': category == '전체' ? null : category,
          'p_today': _today(),
        })),
        watch: _watchGroupList,
      );

  @override
  Stream<List<MoldoGroup>> getMyGroupsStream(String uid) => _liveQuery(
        () async {
          final groups = _parseGroups(
              await _call('list_my_groups', {'p_today': _today()}));
          for (final group in groups) {
            _meetSchedules[group.groupId] = _meetSchedule(group);
          }
          return groups;
        },
        watch: _watchGroupList,
      );

  String _meetSchedule(MoldoGroup group) =>
      '${group.meetTime} ${group.meetDays}';

  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) => _liveQuery(
        () async {
          final group = MoldoGroup.fromMap(
            Map<String, dynamic>.from(
              await _call('get_group', {
                'p_group_id': groupId,
                'p_today': _today(),
              }) as Map,
            ),
          );
          // 모임방을 보는 동안 방장이 약속을 바꾸면 목록과 예약된 알림도 맞춘다.
          final schedule = _meetSchedule(group);
          final known = _meetSchedules[groupId];
          if (known != null && known != schedule) {
            _meetSchedules[groupId] = schedule;
            _groupListChanges.add(null);
          }
          return group;
        },
        watch: (onChange) => _backend.watchGroup(groupId, onChange),
        poll: pollInterval,
      );

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
    List<String> memberUids,
  ) {
    if (memberUids.isEmpty) return Stream.value(const []);
    final uids = List<String>.unmodifiable(memberUids);
    return _liveQuery(
      () async {
        final rows = await _backend.fetchMates(uids).timeout(_timeout);
        return rows.map(mateFromRow).toList(growable: false);
      },
      watch: (onChange) => _backend.watchMates(uids, onChange),
      poll: pollInterval,
    );
  }

  @override
  Future<void> refreshGroups() async => _groupListChanges.add(null);

  Future<void> _changeGroups(
    String function,
    Map<String, dynamic> params,
  ) async {
    await _call(function, params);
    _groupListChanges.add(null);
  }

  // --- 개인 상태와 프로필 ---

  @override
  Future<void> updateMyStatus(MateStatus status) => _call('update_my_status', {
        'p_status': {
          ...status.toMap(),
          'startTime': status.startTime.toUtc().toIso8601String(),
          'currentSessionStartTime':
              status.currentSessionStartTime?.toUtc().toIso8601String(),
        },
      });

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
    final updates = <String, dynamic>{
      if (gems != null) 'gems': gems,
      if (exp != null) 'exp': exp,
      if (level != null) 'level': level,
      if (streak != null) 'streak': streak,
      if (lastSuccessDate != null) 'lastSuccessDate': lastSuccessDate,
      if (nickname != null) 'nickname': nickname,
      if (equippedAvatarItems != null)
        'equippedAvatarItems': equippedAvatarItems,
    };
    if (updates.isEmpty) return;
    // 복원 직후의 정산이나 구매가 복원 쓰기를 앞지르지 않게 한다.
    final operation = _profileTail.then((_) async {
      _checkProfileUser(uid);
      // 밀린 구매를 먼저 보내야 서버에서 젬이 두 번 빠지지 않는다.
      const progress = ['gems', 'exp', 'level', 'streak', 'lastSuccessDate'];
      // 이번에 올리는 젬에 든 서버 지급.
      Box<dynamic>? uploading;
      List<dynamic>? grants;
      if (progress.any(updates.containsKey) &&
          Hive.isBoxOpen('settings_$uid')) {
        final box = Hive.box<dynamic>('settings_$uid');
        final wasLedger = box.get(progressLedgerKey) == true;
        if (await syncProgress(box, _callAs(uid))) {
          // 서버가 증감을 받으면 값은 보내지 않는다.
          progress.forEach(updates.remove);
        } else if (!wasLedger && gems != null) {
          updates['gems'] = box.get(AvatarShopRepository.gemsKey) ?? gems;
          uploading = box;
          grants = [...box.get(appliedGemGrantsKey) as Iterable? ?? const []];
        }
      }
      if (updates.isEmpty) return;
      // 앞의 동기화를 기다리는 동안 계정이 바뀌었을 수 있다.
      _checkProfileUser(uid);
      await _call('update_my_profile', {'p_updates': updates});
      await uploading?.put(uploadedGemGrantsKey, grants);
    });
    _profileTail = operation.then<void>((_) {}, onError: (_, __) {});
    await operation;
  }

  @override
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    _checkProfileUser(uid);
    final profile = await _call('get_my_profile');
    _checkProfileUser(uid);
    return profile == null ? null : Map<String, dynamic>.from(profile as Map);
  }

  @override
  Future<void> syncOwnedItems(String uid) {
    final operation = _profileTail.then((_) async {
      _checkProfileUser(uid);
      final box = await Hive.openBox<dynamic>('settings_$uid');
      final call = _callAs(uid);
      await syncProgress(box, call);
      await restoreOwnedItems(box, call);
    });
    _profileTail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  @override
  Future<void> syncGemGrants(String uid) {
    final operation = _grantTail.then((_) => _syncGemGrantsNow(uid));
    _grantTail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<void> _syncGemGrantsNow(String uid) async {
    final box = await Hive.openBox<dynamic>('settings_$uid');
    _checkProfileUser(uid);
    final pending = await _call('pending_gem_grants') as List;
    _checkProfileUser(uid);
    var added = false;
    // 장부를 시작하는 중에 지급을 더하면 어느 쪽에도 안 남으므로, 프로필 쓰기와
    // 차례를 맞춘다.
    final operation = _profileTail.then((_) async {
      _checkProfileUser(uid);
      // 장부가 서기 전에 기기에서 더하면 서버 값을 따를 때 사라지므로 먼저 맞춘다.
      await syncProgress(box, _callAs(uid));
      if (box.get(progressLedgerKey) == true) {
        final ids = [for (final item in pending) (item as Map)['id'] as int];
        // 장부 전에 기기에서 더해 서버에도 올라간 지급은 확인만 한다. 올리지
        // 못한 것은 서버가 더한다.
        final uploaded =
            (box.get(uploadedGemGrantsKey) as Iterable? ?? const []).toSet();
        final known = ids.where(uploaded.contains).toList();
        final fresh = ids.where((id) => !uploaded.contains(id)).toList();
        if (known.isNotEmpty) await _call('ack_gem_grants', {'p_ids': known});
        // 지급의 답을 잃었을 수 있어, 새 지급이 없어도 불러 잔액을 따른다.
        final total = await _call('ack_and_apply_grants', {'p_ids': fresh});
        _checkProfileUser(uid);
        await followServer(box, {'gems': total});
        return;
      }
      final gems = await applyGemGrants(
        box: box,
        grants: [for (final item in pending) GemGrant.fromMap(item as Map)],
        ack: (ids) {
          _checkProfileUser(uid);
          return _call('ack_gem_grants', {'p_ids': ids});
        },
      );
      added = gems != null;
    });
    _profileTail = operation.then<void>((_) {}, onError: (_, __) {});
    await operation;
    if (added) {
      await updateUserProfile(uid, gems: box.get('moldo_gems') as int);
    }
  }

  // --- 모임 가입과 관리 ---

  @override
  Future<String> createGroup(MoldoGroup group) async {
    final created = await _call('create_group', {
      'p_group': {
        'groupName': group.groupName,
        'description': group.description,
        'category': group.category,
        'isApprovalRequired': group.isApprovalRequired,
        'minLevel': group.minLevel,
        'meetTime': group.meetTime,
        'penaltyGems': group.penaltyGems,
        'meetDays': group.meetDays,
        'targetStudySeconds': group.targetStudySeconds,
        'focusSchedules': group.focusSchedules,
      },
    }) as Map;
    _groupListChanges.add(null);
    return created['inviteCode'] as String;
  }

  @override
  Future<void> requestJoinGroup(String groupId, String uid) async {
    await _changeGroups('request_join_group', {'p_group_id': groupId});
    unawaited(_sendPush());
  }

  /// 부르기 전에 할 일은 이미 끝났다. 알림을 보내지 못해도 그 일을 실패로 만들지
  /// 않는다. 보내지 못한 알림은 다음 부름에 함께 간다.
  Future<void> _sendPush() async {
    try {
      await _backend.sendPush();
    } on Object catch (error) {
      debugPrint('[Push] 알림을 보내지 못함: $error');
    }
  }

  @override
  Future<bool> joinGroupByInviteCode(
    String groupId,
    String inviteCode,
    String uid,
  ) async {
    final joined = await _call('join_group_by_code', {
      'p_group_id': groupId,
      'p_code': inviteCode,
    }) as bool;
    if (joined) _groupListChanges.add(null);
    return joined;
  }

  @override
  Future<void> joinGroupDirectly(String groupId, String uid) =>
      _changeGroups('join_group', {'p_group_id': groupId});

  @override
  Future<void> approveMember(String groupId, String targetUid) async {
    await _changeGroups(
        'approve_member', {'p_group_id': groupId, 'p_target': targetUid});
    unawaited(_sendPush());
  }

  @override
  Future<void> rejectMember(String groupId, String targetUid) => _changeGroups(
      'reject_member', {'p_group_id': groupId, 'p_target': targetUid});

  @override
  Future<void> kickMember(String groupId, String targetUid) => _changeGroups(
      'kick_member', {'p_group_id': groupId, 'p_target': targetUid});

  @override
  Future<void> leaveGroup(String groupId, String uid) =>
      _changeGroups('leave_group', {'p_group_id': groupId});

  @override
  Future<void> delegateCreator(
    String groupId,
    String currentUid,
    String newCreatorUid,
  ) =>
      _changeGroups('delegate_creator',
          {'p_group_id': groupId, 'p_target': newCreatorUid});

  @override
  Future<void> deleteGroup(String groupId) =>
      _changeGroups('delete_group', {'p_group_id': groupId});

  @override
  Future<void> updateGroupSettings(
    String groupId, {
    String? name,
    String? description,
    String? meetTime,
    int? penaltyGems,
    List<int>? meetDays,
    int? targetStudySeconds,
    List<String>? focusSchedules,
  }) =>
      _changeGroups('update_group_settings', {
        'p_group_id': groupId,
        'p_updates': <String, dynamic>{
          if (name != null) 'groupName': name,
          if (description != null) 'description': description,
          if (meetTime != null) 'meetTime': meetTime,
          if (penaltyGems != null) 'penaltyGems': penaltyGems,
          if (meetDays != null) 'meetDays': meetDays,
          if (targetStudySeconds != null)
            'targetStudySeconds': targetStudySeconds,
          if (focusSchedules != null) 'focusSchedules': focusSchedules,
        },
      });

  // --- 모임 활동 ---

  @override
  Future<void> postGuestbookMessage(
    String groupId,
    String uid,
    String nickname,
    String message,
  ) =>
      _call('post_guestbook', {'p_group_id': groupId, 'p_message': message});

  @override
  Future<void> reportGuestbookMessage(String groupId, String messageId) =>
      _call('report_guestbook', {'p_message_id': messageId});

  @override
  Future<void> checkInGroup(
    String groupId,
    String uid, {
    required bool isLate,
    String? attendanceDay,
  }) async {
    await _call('check_in_group', {
      'p_group_id': groupId,
      'p_day': attendanceDay ?? _today(),
      'p_is_late': isLate,
    });
    try {
      await syncGemGrants(uid);
    } on SocialException catch (error) {
      // 출석은 이미 저장됐다. 젬은 지급 내역에 남아 다음 동기화 때 반영된다.
      debugPrint('[GemGrant] 반영 보류: $error');
    }
  }

  @override
  Future<void> excuseMemberFromGroup(String groupId, String uid) =>
      _call('excuse_from_group', {'p_group_id': groupId, 'p_day': _today()});

  @override
  Future<void> attackBoss(
    String groupId,
    int damage,
    String uid, {
    String? settlementId,
  }) =>
      _call('attack_boss', {
        'p_group_id': groupId,
        'p_damage': damage,
        'p_settlement_id':
            settlementId ?? 'manual_${DateTime.now().microsecondsSinceEpoch}',
      });

  @override
  Future<void> resetBoss(String groupId) =>
      _call('reset_boss', {'p_group_id': groupId});

  @override
  Future<void> reportGameScore(
    String groupId,
    String uid,
    String gameId,
    int score,
  ) =>
      _call('report_game_score',
          {'p_group_id': groupId, 'p_game_id': gameId, 'p_score': score});

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);
}

/// mates 테이블의 행을 앱 모델로 바꾼다.
MateStatus mateFromRow(Map<String, dynamic> row) {
  String? local(String key) {
    final value = row[key];
    return value is String
        ? DateTime.parse(value).toLocal().toIso8601String()
        : null;
  }

  return MateStatus.fromMap({
    'uid': row['uid'],
    'nickname': row['nickname'],
    'focusSubject': row['focus_subject'],
    'statusMessage': row['status_message'],
    'category': row['category'],
    'isFocusing': row['is_focusing'],
    'startTime': local('start_time'),
    'todayFocusMinutes': row['today_focus_minutes'],
    'weeklyGardenData': row['weekly_garden_data'],
    'weeklyFocusMinutes': row['weekly_focus_minutes'],
    'avatarLevel': row['avatar_level'],
    'equippedAvatarItems': row['equipped_avatar_items'],
    'timerState': row['timer_state'],
    'targetDurationMinutes': row['target_duration_minutes'],
    'currentSessionStartTime': local('current_session_start_time'),
    'targetGroupIds': row['target_group_ids'],
    'groupFocusSeconds': row['group_focus_seconds'],
    'groupFocusDate': row['group_focus_date'],
  });
}

const _errorMessages = {
  'unknown_item': '상점에 없는 물건이에요.',
  'not_authenticated': '로그인이 만료됐어요. 다시 로그인해 주세요.',
  'group_not_found': '모임을 찾을 수 없어요.',
  'not_member': '모임 메이트만 할 수 있어요.',
  'not_creator': '방장만 할 수 있어요.',
  'banned': '이 모임에는 다시 가입할 수 없어요.',
  'level_too_low': '가입에 필요한 레벨이 부족해요.',
  'approval_required': '방장의 승인이 필요한 모임이에요.',
  'request_not_found': '이미 처리된 가입 신청이에요.',
  'cannot_kick_self': '자신은 강퇴할 수 없어요.',
  'creator_must_delegate': '방장을 넘긴 뒤 나갈 수 있어요.',
  'target_not_member': '모임 메이트에게만 방장을 넘길 수 있어요.',
  'message_not_found': '이미 삭제된 글이에요.',
  'invalid_day': '출석할 수 없는 날짜예요.',
  'boss_still_alive': '몬스터를 격파한 뒤 새로 소환할 수 있어요.',
};

SocialException toSocialException(Object error) {
  if (error is SocialException) return error;
  if (error is PostgrestException) {
    // PGRST202: 함수가 없다. 앱이 서버의 SQL보다 먼저 나온 경우다.
    if (error.code == 'PGRST202') {
      return const SocialException('not_supported', '아직 지원하지 않는 기능이에요.');
    }
    final known = _errorMessages[error.message];
    if (known != null) return SocialException(error.message, known);
    // 23514: CHECK 제약 위반
    return error.code == '23514'
        ? const SocialException('invalid_input', '입력한 내용을 다시 확인해 주세요.')
        : const SocialException(
            'server_error', '요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요.');
  }
  if (error is AuthException) {
    return SocialException(
        'not_authenticated', _errorMessages['not_authenticated']!);
  }
  return const SocialException('network', '네트워크 연결을 확인해 주세요.');
}
