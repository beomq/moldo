import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/notification_permission_flow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  test('알림 초기화만으로 OS 권한을 요청하지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await NotificationManager().init();

    expect(calls.map((call) => call.method),
        isNot(contains('requestPermissions')));
    final initialize = calls.singleWhere((call) => call.method == 'initialize');
    final arguments = initialize.arguments as Map<Object?, Object?>;
    expect(arguments['requestAlertPermission'], isFalse);
    expect(arguments['requestBadgePermission'], isFalse);
    expect(arguments['requestSoundPermission'], isFalse);
  });

  test('첫 타이머에서는 권한 요청, 이후 거부 상태에서는 경고를 선택한다', () {
    expect(
      notificationPermissionAction(
        hasPrompted: false,
        isGranted: false,
        isAppEnabled: true,
      ),
      NotificationPermissionAction.request,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: false,
        isAppEnabled: true,
      ),
      NotificationPermissionAction.warnSystemDisabled,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: true,
        isAppEnabled: true,
      ),
      NotificationPermissionAction.proceed,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: true,
        isAppEnabled: false,
      ),
      NotificationPermissionAction.warnAppDisabled,
    );
  });

  test('iOS에는 Android 전용 진행 중 로컬 알림을 표시하지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await NotificationManager().showOngoingTimerNotification(
      id: NotificationManager.ongoingTimerId,
      title: 'focus',
      body: 'remaining',
      remaining: const Duration(minutes: 5),
    );

    expect(calls.map((call) => call.method), isNot(contains('show')));
  });

  test('오래 걸린 이전 알림 전환은 최신 세대를 덮어쓰지 않는다', () async {
    final queue = ActiveTimerNotificationQueue();
    final firstStarted = Completer<void>();
    final releaseFirst = Completer<void>();
    final events = <String>[];
    final firstGeneration = queue.nextGeneration();
    final first = queue.run(firstGeneration, () async {
      events.add('first');
      firstStarted.complete();
      await releaseFirst.future;
    });
    await firstStarted.future;
    final secondGeneration = queue.nextGeneration();
    final stale = queue.run(firstGeneration, () async => events.add('stale'));
    final latest =
        queue.run(secondGeneration, () async => events.add('latest'));

    releaseFirst.complete();
    await Future.wait([first, stale, latest]);

    expect(events, ['first', 'latest']);
  });

  test('아침 시간이 지났으면 다음 날 같은 시각을 예약한다', () {
    expect(
      nextMorningReminderTime(
        now: DateTime(2026, 9, 3, 9, 30),
        hour: 8,
      ),
      DateTime(2026, 9, 4, 8),
    );
    expect(
      nextMorningReminderTime(
        now: DateTime(2026, 9, 3, 7, 30),
        hour: 8,
      ),
      DateTime(2026, 9, 3, 8),
    );
  });

  test('아침 알림과 타이머 알림 ID가 충돌하지 않는다', () {
    expect(
      NotificationManager.morningReminderId,
      isNot(anyOf(
        NotificationManager.focusCompleteId,
        NotificationManager.backgroundFocusCompleteId,
        NotificationManager.breakCompleteId,
        NotificationManager.backgroundBreakCompleteId,
        NotificationManager.ongoingTimerId,
      )),
    );
  });
}
