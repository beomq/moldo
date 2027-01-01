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

  test('누른 알림의 모임만 전하고 모르는 종류는 무시한다', () async {
    await service().start(messaging);
    messaging.taps.add(const RemoteMessage(data: {'kind': 'new_kind'}));
    await pumpEventQueue();
    expect(tappedGroupNotice.value, isNull);

    messaging.taps.add(
        const RemoteMessage(data: {'kind': 'join_request', 'groupId': 'g_1'}));
    await pumpEventQueue();
    expect(tappedGroupNotice.value?.groupId, 'g_1');
    expect(tappedGroupNotice.value?.kind, GroupNoticeKind.joinRequest);
  });

  test('앱을 보고 있을 때 Android는 직접 띄우고 iOS는 시스템에 맡긴다', () async {
    const message = RemoteMessage(
      data: {'kind': 'join_approved', 'groupId': 'g_1'},
      notification: RemoteNotification(title: '아침 코딩', body: '승인했어요'),
    );
    await service().start(messaging);
    messaging.messages.add(message);
    await pumpEventQueue();
    final shown = local.singleWhere((call) => call.method == 'show').arguments
        as Map<Object?, Object?>;
    expect(shown['title'], '아침 코딩');
    expect((shown['platformSpecifics']! as Map)['channelId'], 'group_channel');
    expect(
        GroupNotice.fromPayload(shown['payload']! as String)?.groupId, 'g_1');

    local.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messaging.messages.add(message);
    await pumpEventQueue();
    expect(local.where((call) => call.method == 'show'), isEmpty);
  });
}
