import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/push_service.dart';

import '../support/fake_push_messaging.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePushMessaging messaging;
  late List<Map<String, dynamic>> registered;
  late List<MethodCall> local;
  late bool isAllowed;
  late Box<dynamic> settings;
  String? uid;

  PushService service() => PushService(
        uid: () => uid,
        rpc: (_, params) async => registered.add(params),
      );

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    local = [];
    isAllowed = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        local.add(call);
        return call.method != 'areNotificationsEnabled' || isAllowed;
      },
    );
    messaging = FakePushMessaging();
    registered = [];
    uid = 'me';
    settings = await Hive.openBox<dynamic>('settings_me', bytes: Uint8List(0));
    await Hive.openBox<dynamic>('settings_other', bytes: Uint8List(0));
    await Hive.openBox<String>('moldo_app_settings', bytes: Uint8List(0));
    tappedGroupNotice.value = null;
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await Hive.close();
  });

  test('로그인하고 허용한 기기를 언어와 받을 종류와 함께 한 번만 등록한다', () async {
    final push = service();
    await push.start(messaging);
    await push.sync();
    expect(registered, [
      {
        'p_token': 'token-1',
        'p_locale': 'ko',
        'p_kinds': ['join_request', 'join_approved'],
      },
    ]);

    await settings.put(GroupNoticeKind.joinRequest.settingKey, false);
    await push.setLocale('en');
    expect(registered.last, {
      'p_token': 'token-1',
      'p_locale': 'en',
      'p_kinds': ['join_approved'],
    });
  });

  test('로그인하지 않았거나 휴대폰이 막았으면 토큰을 만들지 않는다', () async {
    isAllowed = false;
    final push = service();
    await push.start(messaging);
    isAllowed = true;
    uid = null;
    await push.sync();
    expect(messaging.issued, 0);
    expect(registered, isEmpty);
  });

  for (final (name, stop) in [
    ('로그아웃하면', () async => uid = null),
    ('모임 알림을 끄면', () async => settings.put(groupNoticesEnabledKey, false)),
    ('휴대폰이 막으면', () async => isAllowed = false),
  ]) {
    test('$name 토큰을 버린다', () async {
      final push = service();
      await push.start(messaging);
      await stop();
      await push.sync();
      await push.sync();
      expect(messaging.deleted, 1);
    });
  }

  test('오프라인에서 로그아웃하면 다음에 앱을 열 때 토큰을 마저 버린다', () async {
    await service().start(messaging);
    uid = null;
    messaging.isOffline = true;
    await service().start(messaging);
    expect(messaging.deleted, 0);

    messaging.isOffline = false;
    await service().start(messaging);
    expect(messaging.deleted, 1);
  });

  test('토큰을 기다리는 동안 계정이 바뀌면 새 계정으로만 등록한다', () async {
    final push = service();
    messaging.hold = Completer<void>();
    final started = push.start(messaging);
    await messaging.asked.future;
    uid = 'other';
    final changed = push.sync();
    messaging.hold!.complete();
    await Future.wait([started, changed]);
    expect(registered, hasLength(1));
  });

  test('토큰이 바뀌면 새 토큰을 등록한다', () async {
    final push = service();
    await push.start(messaging);
    messaging.value = 'token-2';
    messaging.changes.add('token-2');
    await pumpEventQueue();
    expect(
        registered.map((params) => params['p_token']), ['token-1', 'token-2']);
  });

  test('등록에 실패해도 예외를 던지지 않고 다음에 다시 등록한다', () async {
    var isDown = true;
    final push = PushService(
      uid: () => uid,
      rpc: (_, params) async {
        if (isDown) throw StateError('server down');
        registered.add(params);
      },
    );
    await push.start(messaging);
    isDown = false;
    await push.sync();
    expect(registered, hasLength(1));
  });

  const approved = RemoteMessage(
    data: {'kind': 'join_approved', 'groupId': 'g_1', 'recipient': 'me'},
    notification: RemoteNotification(title: '아침 코딩', body: '승인했어요'),
  );

  Future<List<Object?>> shownAfter(Future<void> Function() change) async {
    await service().start(messaging);
    await change();
    messaging.messages.add(approved);
    await pumpEventQueue();
    return [
      for (final call in local)
        if (call.method == 'show') call.arguments,
    ];
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    group('${platform.name}에서 앱을 보고 있을 때', () {
      setUp(() {
        debugDefaultTargetPlatformOverride = platform;
        if (platform == TargetPlatform.iOS) {
          IOSFlutterLocalNotificationsPlugin.registerWith();
        }
      });

      test('온 알림을 한 번 띄우고, 누르면 그 모임이 열리게 한다', () async {
        final shown = (await shownAfter(() async {})).single! as Map;
        expect(shown['title'], '아침 코딩');
        expect(GroupNotice.fromPayload(shown['payload'] as String)?.groupId,
            'g_1');
        if (platform == TargetPlatform.android) {
          expect((shown['platformSpecifics'] as Map)['channelId'],
              'group_channel');
        }
      });

      for (final (name, change) in <(String, Future<void> Function())>[
        ('로그아웃한 뒤', () async => uid = null),
        ('다른 계정으로 바꾼 뒤', () async => uid = 'other'),
        ('모임 알림을 끈 뒤', () => settings.put(groupNoticesEnabledKey, false)),
        (
          '그 종류를 끈 뒤',
          () => settings.put(GroupNoticeKind.joinApproved.settingKey, false)
        ),
      ]) {
        test('$name 늦게 온 알림은 띄우지 않는다', () async {
          expect(await shownAfter(change), isEmpty);
        });
      }
    });
  }

  test('지금 로그인한 사람에게 온, 아는 종류의 알림만 눌렀을 때 연다', () async {
    await service().start(messaging);
    Future<GroupNotice?> tap(String kind, String recipient) async {
      messaging.taps.add(RemoteMessage(
          data: {'kind': kind, 'groupId': 'g_1', 'recipient': recipient}));
      await pumpEventQueue();
      return tappedGroupNotice.value;
    }

    expect(await tap('new_kind', 'me'), isNull);
    expect(await tap('join_request', 'other'), isNull);
    final notice = await tap('join_request', 'me');
    expect(notice?.groupId, 'g_1');
    expect(notice?.kind, GroupNoticeKind.joinRequest);
  });
}
