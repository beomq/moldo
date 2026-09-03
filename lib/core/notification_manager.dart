import 'dart:typed_data';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationManager {
  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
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

    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.now(tz.local).add(delay),
      platformDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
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
    await cancelNotification(100);
    await scheduleNotification(
      id: 100,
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
      fullScreenIntent: true,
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
    if (delay.inSeconds <= 0) {
      await showAlarmNotification(id: id, title: title, body: body);
      return;
    }
    final NotificationDetails platformDetails = NotificationDetails(
      android: _alarmAndroidDetails(),
      iOS: _alarmDarwinDetails(),
    );
    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.now(tz.local).add(delay),
      platformDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// 실시간(진행 중) 알림을 위한 OS 알림 권한 요청.
  /// 허용되면 true, 거부/미지원이면 false 반환.
  Future<bool> requestPermissions() async {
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
      final granted = await androidImpl.requestNotificationsPermission();
      await androidImpl.requestExactAlarmsPermission();
      await androidImpl.requestFullScreenIntentPermission();
      return granted ?? false;
    }

    return false;
  }

  Future<bool> areNotificationsEnabled() async {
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
    await _notificationsPlugin.cancelAll();
  }

  Future<void> cancelNotification(int id) async {
    await _notificationsPlugin.cancel(id);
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
