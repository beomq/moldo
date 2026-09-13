import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class ActiveTimerNotificationQueue {
  int _generation = 0;
  Future<void> _tail = Future.value();

  int nextGeneration() => ++_generation;

  Future<void> run(int generation, Future<void> Function() operation) {
    final next = _tail.then((_) async {
      if (generation != _generation) return;
      await operation();
    });
    _tail = next.then<void>((_) {}, onError: (_, __) {});
    return next;
  }
}

class NotificationManager {
  static const focusCompleteId = 100;
  static const backgroundFocusCompleteId = 101;
  static const breakCompleteId = 200;
  static const backgroundBreakCompleteId = 201;
  static const ongoingTimerId = 400;
  static const morningReminderId = 500;

  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  final ActiveTimerNotificationQueue activeTimerQueue =
      ActiveTimerNotificationQueue();

  Future<void> init() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );

    await _notificationsPlugin.initialize(
      initializationSettings,
    );
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'timer_channel',
      '타이머 알림',
      channelDescription: '집중 시간 및 휴식 시간 종료 알림 채널입니다.',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    );

    const DarwinNotificationDetails darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    await _notificationsPlugin.show(
      id,
      title,
      body,
      platformDetails,
    );
  }

  Future<void> showOngoingTimerNotification({
    required int id,
    required String title,
    required String body,
    required Duration remaining,
  }) async {
    // iOS ongoing state is represented solely by ActivityKit. A Darwin local
    // notification has no chronometer and otherwise leaves a stale text card.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) return;
    await init();
    final int targetEpoch =
        DateTime.now().add(remaining).millisecondsSinceEpoch;

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'timer_ongoing_channel',
      '진행 중인 타이머',
      channelDescription: '백그라운드에서 진행 상태를 표시합니다.',
      importance: Importance.low,
      priority: Priority.low,
      showWhen: true,
      usesChronometer: true,
      chronometerCountDown: true,
      when: targetEpoch,
      ongoing: true,
      onlyAlertOnce: true,
    );

    const DarwinNotificationDetails darwinDetails = DarwinNotificationDetails(
      presentAlert: false,
      presentBadge: false,
      presentSound: false,
    );

    final NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    await _notificationsPlugin.show(
      id,
      title,
      body,
      platformDetails,
    );
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required Duration delay,
  }) async {
    await init();
    if (delay.inSeconds <= 0) return;

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'timer_channel_schedule',
      '예약 타이머 알림',
      channelDescription: '예약된 타이머 종료 알림 채널입니다.',
      importance: Importance.max,
      priority: Priority.high,
    );

    const DarwinNotificationDetails darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    final scheduleMode = await _androidScheduleMode();
    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.now(tz.local).add(delay),
      platformDetails,
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> scheduleMorningReminder({
    required String title,
    required String body,
    int hour = 8,
  }) async {
    final now = DateTime.now();
    final scheduledAt = nextMorningReminderTime(now: now, hour: hour);
    await cancelNotification(morningReminderId);
    await scheduleNotification(
      id: morningReminderId,
      title: title,
      body: body,
      delay: scheduledAt.difference(now),
    );
  }

  // ── 집중↔휴식 전환 "알람 스타일" 알림 ──────────────────────────
  // 알람 채널/볼륨(USAGE_ALARM), 진동 패턴, 잠금화면 풀스크린으로 알람처럼 울린다.
  AndroidNotificationDetails _alarmAndroidDetails() {
    return AndroidNotificationDetails(
      'timer_alarm_channel',
      '타이머 전환 알람',
      channelDescription: '집중·휴식 전환을 알람처럼 알려주는 채널입니다.',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      playSound: true,
      enableVibration: true,
      vibrationPattern: Int64List.fromList(const [0, 600, 300, 600, 300, 600]),
      visibility: NotificationVisibility.public,
      autoCancel: true,
    );
  }

  DarwinNotificationDetails _alarmDarwinDetails() {
    return const DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
  }

  /// 즉시 알람 스타일 알림 (포그라운드에서 전환 시점 도달).
  Future<void> showAlarmNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    final NotificationDetails platformDetails = NotificationDetails(
      android: _alarmAndroidDetails(),
      iOS: _alarmDarwinDetails(),
    );
    await _notificationsPlugin.show(id, title, body, platformDetails);
  }

  /// 예약 알람 스타일 알림 (백그라운드에서 전환 시점에 발화).
  Future<void> scheduleAlarmNotification({
    required int id,
    required String title,
    required String body,
    required Duration delay,
  }) async {
    await init();
    if (delay.inSeconds <= 0) {
      await showAlarmNotification(id: id, title: title, body: body);
      return;
    }
    final NotificationDetails platformDetails = NotificationDetails(
      android: _alarmAndroidDetails(),
      iOS: _alarmDarwinDetails(),
    );
    final scheduleMode = await _androidScheduleMode();
    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.now(tz.local).add(delay),
      platformDetails,
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// 실시간(진행 중) 알림을 위한 OS 알림 권한 요청.
  /// 허용되면 true, 거부/미지원이면 false 반환.
  Future<bool> requestPermissions() async {
    await init();
    final iosImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosImpl != null) {
      final granted = await iosImpl.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    final androidImpl =
        _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      final notificationsGranted =
          await androidImpl.requestNotificationsPermission() ?? false;
      await androidImpl.requestExactAlarmsPermission();
      return notificationsGranted;
    }

    return false;
  }

  Future<bool> areNotificationsEnabled() async {
    await init();
    final iosImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosImpl != null) {
      final permissions = await iosImpl.checkPermissions();
      return permissions?.isEnabled ?? false;
    }

    final androidImpl =
        _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      return await androidImpl.areNotificationsEnabled() ?? false;
    }

    return false;
  }

  Future<void> cancelAllNotifications() async {
    await init();
    await _notificationsPlugin.cancelAll();
  }

  Future<void> cancelNotification(int id) async {
    await init();
    await _notificationsPlugin.cancel(id);
  }

  Future<void> cancelActiveTimerNotifications() async {
    for (final id in const [
      focusCompleteId,
      backgroundFocusCompleteId,
      breakCompleteId,
      backgroundBreakCompleteId,
      ongoingTimerId,
    ]) {
      await cancelNotification(id);
    }
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    final androidImpl =
        _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
    final canScheduleExact =
        await androidImpl.canScheduleExactNotifications() ?? false;
    return canScheduleExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }
}

DateTime nextMorningReminderTime({
  required DateTime now,
  required int hour,
}) {
  if (hour < 0 || hour > 23) {
    throw RangeError.range(hour, 0, 23, 'hour');
  }
  var scheduledAt = DateTime(now.year, now.month, now.day, hour);
  if (!scheduledAt.isAfter(now)) {
    scheduledAt = scheduledAt.add(const Duration(days: 1));
  }
  return scheduledAt;
}
