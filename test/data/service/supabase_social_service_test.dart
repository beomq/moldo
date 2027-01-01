import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/supabase_social_service.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_push_messaging.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeBackend backend;
  late SupabaseSocialService service;

  setUp(() {
    backend = _FakeBackend();
    service = SupabaseSocialService(backend: backend);
  });

  test('조회 도중 계정이 바뀌면 지난 응답과 지난 계정의 쓰기를 거부한다', () async {
    final response = Completer<Map<String, dynamic>>();
    backend.results['get_my_profile'] = response.future;
    final read = service.getUserProfile('u');
    expect(backend.calls.single.$1, 'get_my_profile');
    backend.currentUid = 'other';
    response.complete({'gems': 3});
    await expectLater(read, throwsA(isA<SocialException>()));
    await expectLater(service.updateUserProfile('u', gems: 3),
        throwsA(isA<SocialException>()));
    expect(backend.calls, hasLength(1));
  });

  test('복원 직후 적립한 값을 앞선 쓰기보다 나중에 전송한다', () async {
    final first = Completer<void>();
    backend.results['update_my_profile'] = first.future;
    final restore = service.updateUserProfile('u', gems: 1000);
    final reward = service.updateUserProfile('u', gems: 1020);
    await backend.firstCall.future.timeout(const Duration(seconds: 5));
    expect(backend.calls, hasLength(1));
    first.complete();
    await Future.wait([restore, reward]);
    expect(backend.calls.map((call) => (call.$2['p_updates'] as Map)['gems']),
        [1000, 1020]);
  });

  test('밀린 구매를 젬보다 먼저 보내고, 못 보내면 다른 값은 보내지 않는다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    await box.putAll({
      'moldo_gems': 800,
      'shop_pending_v1': [
        {'opId': 'op-1', 'itemId': 'head_beanie'},
      ],
    });
    addTearDown(box.close);
    // 증감 함수가 아직 없는 서버.
    const noLedger = PostgrestException(message: '', code: 'PGRST202');
    backend.errors['start_progress_ledger'] = noLedger;
    backend.errors['buy_item'] = TimeoutException('응답 없음');

    await expectLater(service.updateUserProfile('u', gems: 800, exp: 5),
        throwsA(isA<SocialException>()));
    expect(backend.calls.map((call) => call.$1),
        ['start_progress_ledger', 'update_my_profile', 'buy_item']);
    expect(backend.calls[1].$2['p_updates'], {'gems': 1000});
    final sent = backend.calls.last.$2;

    backend.errors.remove('buy_item');
    backend.calls.clear();
    backend.results['buy_item'] = {'status': 'bought', 'gems': 800};
    await service.updateUserProfile('u', gems: 800, exp: 5);

    expect(backend.calls.map((call) => call.$1), [
      'start_progress_ledger',
      'update_my_profile',
      'buy_item',
      'update_my_profile',
      'update_my_profile',
    ]);
    expect(backend.calls[2].$2, sent);
    expect(backend.calls.last.$2['p_updates'], {'gems': 800, 'exp': 5});
  });

  test('새 기기에서 로그인하면 계정에 남은 장식과 테마가 돌아온다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    backend.results['get_my_profile'] = {
      'gems': 10,
      'exp': 0,
      'level': 1,
      'streak': 0,
      'lastSuccessDate': null,
      'nickname': '나',
    };
    backend.results['keep_items'] = ['cyber', 'head_crown'];
    backend.results['start_progress_ledger'] = <String, dynamic>{'first': true};

    await synchronizeUserProfileData(
      box: box,
      uid: 'u',
      socialNickname: null,
      socialService: service,
    );

    expect(box.get('avatar_owned_items_v1'), ['head_crown']);
    expect(box.get('unlocked_themes'), ['default', 'cyber']);
  });

  test('서버가 증감을 받으면 젬과 경험치 값은 보내지 않는다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({'progress_ledger_v1': true, 'moldo_gems': 800});

    await service.updateUserProfile('u', gems: 800, exp: 5, nickname: '나');

    expect(backend.calls.single.$2['p_updates'], {'nickname': '나'});
  });

  test('밀린 증감을 먼저 보낸 뒤 지급을 더한 서버의 잔액을 따른다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'progress_ledger_v1': true,
      'moldo_gems': 107,
      'shop_pending_v1': [
        {'opId': 'op', 'gems': '7', 'exp': '0', 'day': '2026-12-26'},
      ],
    });
    backend.results['apply_progress'] = <String, dynamic>{'gems': 107};
    backend.results['pending_gem_grants'] = [
      {'id': 3, 'amount': 50},
    ];
    backend.results['ack_and_apply_grants'] = 157;

    await service.syncGemGrants('u');

    expect(backend.calls.map((call) => call.$1),
        ['pending_gem_grants', 'apply_progress', 'ack_and_apply_grants']);
    expect(box.get('moldo_gems'), 157);
    expect(backend.calls.last.$2['p_ids'], [3]);
  });

  test('기기에 이미 더한 지급은 확인만 하고 서버에 다시 더하지 않는다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'progress_ledger_v1': true,
      'moldo_gems': 150,
      'applied_gem_grants_v1': [3],
      'uploaded_gem_grants_v1': [3],
    });
    backend.results['pending_gem_grants'] = [
      {'id': 3, 'amount': 50},
    ];

    await service.syncGemGrants('u');

    expect(backend.calls.map((call) => call.$1),
        ['pending_gem_grants', 'ack_gem_grants', 'ack_and_apply_grants']);
    expect(backend.calls.last.$2['p_ids'], isEmpty);
    expect(box.get('moldo_gems'), 150);
  });

  test('장부로 넘어가는 중에 받은 지급은 장부가 선 뒤에 서버가 더한다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.put('moldo_gems', 100);
    final started = Completer<Map<String, dynamic>>();
    backend.results['start_progress_ledger'] = started.future;
    backend.results['pending_gem_grants'] = [
      {'id': 9, 'amount': 50},
    ];
    backend.results['ack_and_apply_grants'] = 150;

    final switching = service.updateUserProfile('u', gems: 100);
    final granting = service.syncGemGrants('u');
    await pumpEventQueue();
    started.complete({'first': true, 'gems': 100});
    await Future.wait([switching, granting]);

    final names = backend.calls.map((call) => call.$1);
    expect(names, contains('ack_and_apply_grants'));
    expect(names, isNot(contains('ack_gem_grants')));
    expect(box.get('moldo_gems'), 150);
  });

  test('장부를 시작하다 끊긴 뒤의 지급은 기준값을 올린 다음에 더한다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'moldo_gems': 100,
      'progress_start_v1': {
        'counted': <String>[],
        'values': {'p_op_id': 'start', 'p_gems': 100},
      },
    });
    backend.results['start_progress_ledger'] = <String, dynamic>{
      'first': true,
      'gems': 100,
    };
    backend.results['pending_gem_grants'] = [
      {'id': 9, 'amount': 50},
    ];
    backend.results['ack_and_apply_grants'] = 150;

    await service.syncGemGrants('u');

    expect(backend.calls.map((call) => call.$1), [
      'pending_gem_grants',
      'start_progress_ledger',
      'ack_and_apply_grants',
    ]);
    expect(box.get('moldo_gems'), 150);
  });

  test('지급의 답을 잃어도 다음에 서버의 잔액을 따른다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({'progress_ledger_v1': true, 'moldo_gems': 100});
    backend.results['pending_gem_grants'] = <dynamic>[];
    backend.results['ack_and_apply_grants'] = 150;

    await service.syncGemGrants('u');

    expect(box.get('moldo_gems'), 150);
  });

  test('보내는 중에 계정이 바뀌면 남은 것은 보내지 않는다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'progress_ledger_v1': true,
      'shop_pending_v1': [
        {'opId': 'a', 'gems': '1', 'exp': '0', 'day': '2026-12-26'},
        {'opId': 'b', 'gems': '2', 'exp': '0', 'day': '2026-12-26'},
      ],
    });
    final first = Completer<Map<String, dynamic>>();
    backend.results['apply_progress'] = first.future;

    final sending = service.updateUserProfile('u', gems: 3);
    await backend.firstCall.future.timeout(const Duration(seconds: 5));
    backend.currentUid = 'other';
    first.complete(<String, dynamic>{});

    await expectLater(sending, throwsA(isA<SocialException>()));
    expect(backend.calls, hasLength(1));
    expect((box.get('shop_pending_v1') as List).single['opId'], 'b');
  });

  test('증감을 보내는 동안 계정이 바뀌면 닉네임도 보내지 않는다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'progress_ledger_v1': true,
      'shop_pending_v1': [
        {'opId': 'a', 'gems': '1', 'exp': '0', 'day': '2026-12-26'},
      ],
    });
    final first = Completer<Map<String, dynamic>>();
    backend.results['apply_progress'] = first.future;

    final sending = service.updateUserProfile('u', gems: 1, nickname: '나');
    await backend.firstCall.future.timeout(const Duration(seconds: 5));
    backend.currentUid = 'other';
    first.complete(<String, dynamic>{});

    await expectLater(sending, throwsA(isA<SocialException>()));
    expect(backend.calls.map((call) => call.$1), ['apply_progress']);
  });

  Future<Box<dynamic>> appliedButUnacked({required bool first}) async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    // 기기에는 더했지만 확인이 끊겨 서버에 올리지 못한 지급.
    await box.putAll({
      'moldo_gems': 150,
      'applied_gem_grants_v1': [3],
    });
    backend.results['start_progress_ledger'] = <String, dynamic>{
      'first': first,
      'gems': first ? 150 : 100,
    };
    backend.results['pending_gem_grants'] = [
      {'id': 3, 'amount': 50},
    ];
    backend.results['ack_and_apply_grants'] = first ? 150 : 150;
    await service.syncGemGrants('u');
    return box;
  }

  test('다른 기기가 장부를 시작했으면 올리지 못한 지급을 서버가 더한다', () async {
    final box = await appliedButUnacked(first: false);

    expect(backend.calls.map((call) => call.$1),
        isNot(contains('ack_gem_grants')));
    expect(backend.calls.last.$2['p_ids'], [3]);
    expect(box.get('moldo_gems'), 150);
  });

  test('이 기기의 값으로 장부를 시작했으면 그 지급은 확인만 한다', () async {
    await appliedButUnacked(first: true);

    expect(backend.calls.map((call) => call.$1), [
      'pending_gem_grants',
      'start_progress_ledger',
      'ack_gem_grants',
      'ack_and_apply_grants',
    ]);
    expect(backend.calls.last.$2['p_ids'], isEmpty);
  });

  test('서버가 모르는 물건은 줄에서 빼고 뒤의 적립을 보낸다', () async {
    final box = await Hive.openBox<dynamic>('settings_u', bytes: Uint8List(0));
    addTearDown(box.close);
    await box.putAll({
      'progress_ledger_v1': true,
      'shop_pending_v1': [
        {'opId': 'a', 'itemId': 'head_beanie'},
        {'opId': 'b', 'gems': '7', 'exp': '0', 'day': '2026-12-26'},
      ],
    });
    backend.errors['buy_item'] =
        const PostgrestException(message: 'unknown_item', code: 'P0001');
    backend.results['apply_progress'] = <String, dynamic>{};

    await service.updateUserProfile('u', gems: 1);

    expect(
        backend.calls.map((call) => call.$1), ['buy_item', 'apply_progress']);
    expect(box.get('shop_pending_v1'), isEmpty);
  });

  test('모든 RPC 호출이 마이그레이션의 함수 이름과 인자에 일치한다', () async {
    final temp = await Directory.systemTemp.createTemp('rpc_contract_');
    Hive.init(temp.path);
    addTearDown(() async {
      await Hive.close();
      await temp.delete(recursive: true);
    });
    backend.results.addAll({
      'pending_gem_grants': [
        {'id': 1, 'amount': 5},
      ],
      'join_group_by_code': true,
      'create_group': {'inviteCode': 'ABCD1234'},
      'get_group': _group('g'),
      'list_groups': <dynamic>[],
      'list_my_groups': <dynamic>[],
      'keep_items': <dynamic>[],
      'buy_item': {'status': 'bought', 'gems': 0},
      'start_progress_ledger': <String, dynamic>{'first': true},
    });
    final group = MoldoGroup.fromMap(_group('g'));
    final settings = await Hive.openBox<dynamic>('settings_u');
    await settings.put('shop_pending_v1', [
      {'opId': 'op-1', 'itemId': 'head_beanie'},
    ]);

    await service.updateMyStatus(_status());
    await service.getGroupsStream(category: '개발').first;
    await service.getMyGroupsStream('u').first;
    await service.getGroupDetailStream('g').first;
    expect(await service.createGroup(group), 'ABCD1234');
    await service.requestJoinGroup('g', 'u');
    expect(await service.joinGroupByInviteCode('g', 'code', 'u'), isTrue);
    await service.joinGroupDirectly('g', 'u');
    await service.approveMember('g', 't');
    await service.rejectMember('g', 't');
    await service.kickMember('g', 't');
    await service.leaveGroup('g', 'u');
    await service.delegateCreator('g', 'u', 't');
    await service.deleteGroup('g');
    await service.updateGroupSettings('g', name: '새 이름');
    await service.postGuestbookMessage('g', 'u', 'n', 'm');
    await service.reportGuestbookMessage('g', 'id');
    await service.checkInGroup('g', 'u', isLate: false);
    await service.excuseMemberFromGroup('g', 'u');
    await service.attackBoss('g', 10, 'u', settlementId: 's');
    await service.resetBoss('g');
    await service.reportGameScore('g', 'u', 'slasher', 1);
    await service.updateUserProfile('u', gems: 1);
    await service.getUserProfile('u');
    await service.updateUserProfile('u', nickname: '나');
    await service.syncOwnedItems('u');
    // 증감을 받는 서버의 길.
    backend.results['apply_progress'] = <String, dynamic>{};
    backend.results['start_progress_ledger'] = <String, dynamic>{'first': true};
    backend.results['get_my_profile'] = <String, dynamic>{};
    backend.results['import_legacy_progress'] = <String, dynamic>{};
    backend.results['ack_and_apply_grants'] = 0;
    await settings.putAll({
      'progress_ledger_v1': true,
      'shop_pending_v1': [
        {'opId': 'op-2', 'gems': '1', 'exp': '1', 'day': '2026-12-26'},
      ],
      'legacy_import_v1': {'gems': 1, 'exp': 0, 'level': 1, 'streak': 0},
    });
    await service.syncOwnedItems('u');
    await settings.put('applied_gem_grants_v1', [2]);
    await settings.put('uploaded_gem_grants_v1', [2]);
    backend.results['pending_gem_grants'] = [
      {'id': 1, 'amount': 5},
      {'id': 2, 'amount': 5},
    ];
    await service.syncGemGrants('u');
    await settings.put('progress_ledger_v1', false);
    await service.syncOwnedItems('u');
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => true,
    );
    await PushService(uid: () => 'u', rpc: backend.rpc)
        .start(FakePushMessaging());

    final declared = _declaredFunctions();
    for (final (name, params) in backend.calls) {
      final signature = declared[name];
      expect(signature, isNotNull, reason: '$name 함수가 스키마에 없다');
      expect(signature!.all, containsAll(params.keys), reason: name);
      expect(params.keys, containsAll(signature.required), reason: name);
    }
    final called = {for (final (name, _) in backend.calls) name};
    expect(
      declared.keys.toSet().difference(called),
      _calledByEdgeFunctions(),
      reason: '앱과 서버 함수가 모두 쓰지 않는 RPC가 있다',
    );
  });

  test('시각은 UTC로 보내고 받은 시각은 기기 시간으로 바꾼다', () async {
    final start = DateTime(2026, 12, 22, 9);
    await service.updateMyStatus(_status(startTime: start));

    final sent = backend.calls.single.$2['p_status'] as Map;
    expect(sent['startTime'], start.toUtc().toIso8601String());

    final mate = mateFromRow({
      'uid': 'u',
      'start_time': start.toUtc().toIso8601String(),
      'timer_state': 'focusing',
      'target_group_ids': ['g'],
      'group_focus_seconds': {'g': 60},
    });
    expect(mate.startTime, start);
    expect(mate.targetsGroup('g'), isTrue);
    expect(mate.targetsGroup('other'), isFalse);
    expect(mate.groupFocusSeconds, {'g': 60});
  });

  test('실시간 변경을 받으면 다시 읽고 구독을 취소하면 채널을 닫는다', () async {
    backend.results['get_group'] = _group('g', name: '처음');
    final names = <String>[];
    final subscription = service
        .getGroupDetailStream('g')
        .listen((group) => names.add(group.groupName));
    await pumpEventQueue();

    backend.results['get_group'] = _group('g', name: '변경');
    backend.groupListeners.single();
    backend.groupListeners.single();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(names, ['처음', '변경']);
    await subscription.cancel();
    expect(backend.groupListeners, isEmpty);
  });

  test('보고 있던 화면은 일시적 오류로 비우지 않지만 강퇴되면 알린다', () async {
    backend.results['get_group'] = _group('g');
    final events = <String>[];
    final subscription = service.getGroupDetailStream('g').listen(
          (_) => events.add('data'),
          onError: (Object error) =>
              events.add((error as SocialException).code),
        );
    await pumpEventQueue();

    backend.errors['get_group'] = const SocketException('offline');
    backend.groupListeners.single();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(events, ['data']);

    backend.errors['get_group'] =
        const PostgrestException(message: 'not_member', code: '42501');
    backend.groupListeners.single();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(events, ['data', 'not_member']);
    await subscription.cancel();
  });

  test('가입하면 열려 있던 모임 목록을 다시 불러온다', () async {
    backend.results['list_my_groups'] = <dynamic>[];
    final counts = <int>[];
    final subscription = service
        .getMyGroupsStream('u')
        .listen((groups) => counts.add(groups.length));
    await pumpEventQueue();

    backend.results['list_my_groups'] = [_group('g')];
    await service.joinGroupDirectly('g', 'u');
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(counts, [0, 1]);
    await subscription.cancel();
  });

  test('신청과 승인이 끝난 뒤에만 알림을 보내고, 못 보내도 그 일은 성공이다', () async {
    backend.pushError = StateError('push down');
    await service.requestJoinGroup('g', 'u');
    expect(backend.pushes, 1);
    await service.approveMember('g', 't');
    expect(backend.pushes, 2);

    await service.rejectMember('g', 't');
    backend.errors['request_join_group'] =
        const PostgrestException(message: 'banned');
    await expectLater(
        service.requestJoinGroup('g', 'u'), throwsA(isA<SocialException>()));
    expect(backend.pushes, 2);
  });

  test('모임방을 보는 동안 약속이 바뀌면 내 모임 목록도 다시 불러온다', () async {
    Map<String, dynamic> at(String time) => {..._group('g'), 'meetTime': time};
    backend.results['list_my_groups'] = [at('07:00')];
    backend.results['get_group'] = at('07:00');
    final times = <String>[];
    final changed = Completer<void>();
    final list = service.getMyGroupsStream('u').listen((groups) {
      times.add(groups.single.meetTime);
      if (times.length == 2) changed.complete();
    });
    await pumpEventQueue();
    final room = service.getGroupDetailStream('g').listen((_) {});
    await pumpEventQueue();

    backend.results['list_my_groups'] = [at('21:00')];
    backend.results['get_group'] = at('21:00');
    backend.groupListeners.single();
    await changed.future.timeout(const Duration(seconds: 5));

    expect(times, ['07:00', '21:00']);
    await room.cancel();
    await list.cancel();
  });

  test('서버 오류 코드를 사용자 문구로 바꾼다', () {
    expect(
      toSocialException(const PostgrestException(message: 'banned')).toString(),
      '이 모임에는 다시 가입할 수 없어요.',
    );
    expect(
      toSocialException(
        const PostgrestException(
            message: 'relation secret_table', code: '42P01'),
      ).toString(),
      isNot(contains('secret_table')),
    );
    expect(toSocialException(TimeoutException('t')).code, 'network');
    expect(toSocialException(TimeoutException('t')).isPermanent, isFalse);
  });
}

typedef _Signature = ({Set<String> all, Set<String> required});

/// Edge Function이 부르는 RPC. 앱은 직접 부르지 않는다.
Set<String> _calledByEdgeFunctions() {
  final source =
      File('supabase/functions/_shared/backend.ts').readAsStringSync();
  return {
    for (final match in RegExp(r"#rpc\('(\w+)'").allMatches(source))
      match.group(1)!,
  };
}

Map<String, _Signature> _declaredFunctions() {
  final sql = Directory('supabase/migrations')
      .listSync()
      .whereType<File>()
      .map((file) => file.readAsStringSync())
      .join('\n');
  final pattern =
      RegExp(r'create function public\.(\w+)\(([^)]*)\)', multiLine: true);
  return {
    for (final match in pattern.allMatches(sql))
      match.group(1)!: (
        all: {
          for (final arg in _arguments(match.group(2)!)) arg.split(' ').first,
        },
        required: {
          for (final arg in _arguments(match.group(2)!))
            if (!arg.contains(' default ')) arg.split(' ').first,
        },
      ),
  };
}

Iterable<String> _arguments(String source) =>
    source.split(',').map((arg) => arg.trim()).where((arg) => arg.isNotEmpty);

Map<String, dynamic> _group(String id, {String name = '모임'}) => {
      'groupId': id,
      'groupName': name,
      'category': '개발',
      'members': ['u'],
      'createdAt': '2026-12-22T04:00:00.123+00:00',
    };

MateStatus _status({DateTime? startTime}) => MateStatus(
      uid: 'u',
      nickname: 'n',
      focusSubject: '',
      statusMessage: '',
      category: '기타',
      isFocusing: true,
      startTime: startTime ?? DateTime(2026),
      todayFocusMinutes: 1,
      weeklyGardenData: const [0, 0, 0, 0, 0, 0, 0],
      reactionCount: 0,
    );

class _FakeBackend implements SocialBackend {
  int pushes = 0;
  Object? pushError;

  @override
  Future<void> sendPush() async {
    pushes++;
    if (pushError case final error?) throw error;
  }

  @override
  String currentUid = 'u';
  final firstCall = Completer<void>();
  final calls = <(String, Map<String, dynamic>)>[];
  final results = <String, dynamic>{};
  final errors = <String, Object>{};
  final groupListeners = <VoidCallback>[];

  @override
  Future<dynamic> rpc(String function, Map<String, dynamic> params) async {
    calls.add((function, params));
    if (!firstCall.isCompleted) firstCall.complete();
    if (errors[function] case final error?) throw error;
    return results[function];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMates(List<String> uids) async => [];

  @override
  Unsubscribe watchGroup(String groupId, VoidCallback onChange) {
    groupListeners.add(onChange);
    return () async => groupListeners.remove(onChange);
  }

  @override
  Unsubscribe watchMates(List<String> uids, VoidCallback onChange) =>
      () async {};
}
