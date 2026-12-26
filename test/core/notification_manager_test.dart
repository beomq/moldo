import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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

  test('남은 시간을 셀 수 없는 iOS에는 진행 중 알림을 띄우지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await NotificationManager().showOngoingTimerNotification(
      id: NotificationManager.ongoingTimerId,
      title: '몰입 집중 진행 중',
      body: '남은 집중 시간:',
      remaining: const Duration(minutes: 25),
    );

    expect(calls, isNot(contains('show')));
  });

  test('iOS가 예약을 말없이 거부하면 알아챈다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    IOSFlutterLocalNotificationsPlugin.registerWith();
    var isRejected = false;
    final pending = <int>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'zonedSchedule':
          if (!isRejected) pending.add((call.arguments as Map)['id'] as int);
          return null;
        case 'pendingNotificationRequests':
          return [
            for (final id in pending) {'id': id},
          ];
        case 'cancel':
          pending.remove(call.arguments);
          return null;
      }
      return true;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    expect(await NotificationManager().acceptsScheduledAlarms(), isTrue);
    expect(pending, isEmpty, reason: '확인용 예약은 남지 않는다');

    isRejected = true;
    expect(await NotificationManager().acceptsScheduledAlarms(), isFalse);
  });

  test('첫 타이머에서는 권한 요청, 이후 거부 상태에서는 경고를 선택한다', () {
    expect(
      notificationPermissionAction(
        hasPrompted: false,
        isGranted: false,
        isAppEnabled: true,
        shouldWarnLateAlarm: false,
      ),
      NotificationPermissionAction.request,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: false,
        isAppEnabled: true,
        shouldWarnLateAlarm: false,
      ),
      NotificationPermissionAction.warnSystemDisabled,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: true,
        isAppEnabled: true,
        shouldWarnLateAlarm: false,
      ),
      NotificationPermissionAction.proceed,
    );
    expect(
      notificationPermissionAction(
        hasPrompted: true,
        isGranted: true,
        isAppEnabled: false,
        shouldWarnLateAlarm: false,
      ),
      NotificationPermissionAction.warnAppDisabled,
    );
  });

  test('알림을 허용했어도 정한 시각에 울릴 수 없으면 알려 준다', () {
    NotificationPermissionAction actionWhen({required bool isGranted}) =>
        notificationPermissionAction(
          hasPrompted: true,
          isGranted: isGranted,
          isAppEnabled: true,
          shouldWarnLateAlarm: true,
        );

    expect(actionWhen(isGranted: true),
        NotificationPermissionAction.warnLateAlarm);
    // 알림이 아예 오지 않는 상태라면 그 사실을 먼저 알린다.
    expect(actionWhen(isGranted: false),
        NotificationPermissionAction.warnSystemDisabled);
  });

  for (final (month, day) in [(3, 7), (10, 31)]) {
    test('시차가 바뀌어도 $month월 $day일 다음 날의 현지 오전 8시에 알린다', () {
      final next = nextMorningReminderTime(
        now: DateTime(2026, month, day, 20),
        hour: 8,
      );
      expect(next, DateTime(2026, month, day + 1, 8));
    });
  }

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
