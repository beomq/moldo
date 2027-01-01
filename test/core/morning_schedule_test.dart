import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/account_service.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const notifications =
      MethodChannel('dexterous.com/flutter/local_notifications');
  const zone = MethodChannel('com.beomseok.moldo/time_zone');
  const id = NotificationManager.morningReminderId;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Box<dynamic> box;
  late Map<int, Map> pending;
  late bool failCancel;
  late bool permitted;
  Completer<void>? beforeSchedule;
  Completer<void>? release;

  setUp(() async {
    box = await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
    pending = {};
    failCancel = false;
    permitted = true;
    beforeSchedule = release = null;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(
        zone, (call) async => 'America/New_York');
    messenger.setMockMethodCallHandler(notifications, (call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'zonedSchedule':
          beforeSchedule?.complete();
          await release?.future;
          pending[(args as Map)['id'] as int] = args;
          return null;
        case 'cancel':
          if (failCancel) throw PlatformException(code: 'unavailable');
          pending.remove(args is Map ? args['id'] : args);
          return null;
        case 'areNotificationsEnabled':
        case 'requestNotificationsPermission':
          return permitted;
      }
      return true;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(notifications, null);
    messenger.setMockMethodCallHandler(zone, null);
    debugDefaultTargetPlatformOverride = null;
    await Hive.close();
  });

  Future<void> prepare() =>
      prepareMorningReminder(box, goalTitle: '아침 독서', focusSeconds: 1500);

  SettingsViewModel settings() =>
      SettingsViewModel(widgetClear: () async {}, authSignOut: () async {});

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform 아침 알림은 기기 시간대의 8시에 매일 반복한다', () async {
      if (platform == TargetPlatform.iOS) {
        debugDefaultTargetPlatformOverride = platform;
        IOSFlutterLocalNotificationsPlugin.registerWith();
      }
      await prepare();
      final alarm = pending[id]!;
      expect(alarm['body'], contains('아침 독서'));
      expect(alarm['matchDateTimeComponents'], DateTimeComponents.time.index);
      expect(alarm['timeZoneName'], 'America/New_York');
      expect(alarm['scheduledDateTime'], endsWith('T08:00:00'));
    });
  }

  for (final (finish, wait, evening) in [
    (DateTime(2026, 3, 7, 23, 30), Duration.zero, DateTime(2026, 3, 8, 20)),
    (DateTime(2026, 11, 1, 0, 30), Duration.zero, DateTime(2026, 11, 2, 20)),
    (DateTime(2026, 12, 31, 23, 30), Duration.zero, DateTime(2027, 1, 1, 20)),
    (DateTime(2026, 9, 3, 9), Duration.zero, DateTime(2026, 9, 4, 20)),
    (
      DateTime(2026, 12, 31, 23, 59, 59),
      const Duration(seconds: 2),
      DateTime(2027, 1, 1, 20),
    ),
  ]) {
    test('$finish에 마치면 다음 날 저녁 8시에 한 번 알린다', () async {
      await Hive.openBox<StudyData>(currentUserUid, bytes: Uint8List(0));
      var now = finish;
      final timer = TimerViewModel(now: () => now);
      addTearDown(timer.dispose);
      await timer.ready;
      final scheduling = timer.scheduleRetentionNotification(currentUserUid);
      // 예약 차례를 기다리는 동안 자정이 지나도 마친 날이 기준이다.
      now = finish.add(wait);
      final delay = evening.difference(now);
      // 타이머는 지정한 날에 있지만 알림 플러그인은 기기 시각부터 센다.
      final earliest = DateTime.now().add(delay);
      await scheduling;
      final latest = DateTime.now().add(delay);

      final alarm = pending[NotificationManager.eveningReminderId]!;
      final at = DateTime.parse(alarm['scheduledDateTimeISO8601'] as String);
      expect(alarm['matchDateTimeComponents'], isNull);
      expect(
        at.millisecondsSinceEpoch,
        inInclusiveRange(
          earliest.millisecondsSinceEpoch - 1000,
          latest.millisecondsSinceEpoch + 1000,
        ),
      );
    });
  }

  test('일반 타이머 알림은 반복하지 않는다', () async {
    await NotificationManager().scheduleNotification(
        id: 301, title: '타이머', body: '한 번만', delay: const Duration(minutes: 5));
    expect(pending[301]!['matchDateTimeComponents'], isNull);
  });

  test('로그아웃하면 아침과 저녁 알림만 지우고 나머지는 남긴다', () async {
    pending.addAll({301: {}, 101: {}, 400: {}});
    await prepare();
    expect(pending, contains(id));
    await settings().logout();
    expect(pending.keys, [101, 400]);
  });

  test('서버 탈퇴가 실패하면 그대로 두고 성공하면 아침 알림을 지운다', () async {
    await prepare();
    await expectLater(
        AccountService.deleteAccount(
            deleteRemote: () async => throw StateError('offline')),
        throwsStateError);
    expect(pending, contains(id));
    await AccountService.deleteAccount(
      deleteRemote: () async {},
      endSession: () async {},
      eraseLocal: (_) async {},
      clearWidget: () async {},
    );
    expect(pending, isEmpty);
  });

  test('기기가 취소를 거절해도 로그아웃은 끝난다', () async {
    var signedOut = false;
    failCancel = true;
    await SettingsViewModel(
        widgetClear: () async {},
        authSignOut: () async => signedOut = true).logout();
    expect(signedOut, isTrue);
  });

  test('끄기 전에 준비한 알림이 늦게 와도 예약이 되살아나지 않는다', () async {
    beforeSchedule = Completer<void>();
    release = Completer<void>();
    final first = prepare();
    await beforeSchedule!.future;
    final off = settings().setMorningReminderEnabled(false);
    await pumpEventQueue();
    release!.complete();
    await first;
    await off;
    expect(pending, isEmpty);
    await prepare();
    expect(pending, isEmpty);
  });

  test('설정을 켰지만 권한이 없으면 도착 불가를 알려 준다', () async {
    permitted = false;
    await box.put('notification_permission_prompted', true);
    expect(await settings().setMorningReminderEnabled(true), isFalse);
    expect(await settings().isMorningReminderEnabled(), isTrue);
  });
}
