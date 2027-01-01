import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationManager {
  static const focusCompleteId = 100;
  static const backgroundFocusCompleteId = 101;
  static const breakCompleteId = 200;
  static const backgroundBreakCompleteId = 201;
  static const eveningReminderId = 301;
  static const ongoingTimerId = 400;
  static const morningReminderId = 500;
  static const _scheduleProbeId = 900;
  static const _firstMeetStartId = 1000;
  static const maxMeetStarts = 40;
  static const _firstGroupNoticeId = 2000;

  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  bool _hasReadLaunchTap = false;

  Future<void> init() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@drawable/ic_notification');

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
      settings: initializationSettings,
      onDidReceiveNotificationResponse: _openTapped,
    );
    // 앱이 꺼져 있을 때 온 푸시는 시스템이 띄우므로 채널이 미리 있어야 한다.
    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _groupChannelId,
          _groupChannelName,
          description: _groupChannelDescription,
          importance: Importance.high,
        ));
  }

  static void _openTapped(NotificationResponse response) {
    final notice = GroupNotice.fromPayload(response.payload);
    if (notice != null) tappedGroupNotice.value = notice;
  }

  /// 꺼진 앱을 예약 알림으로 열었으면 그 누름을 한 번만 전한다.
  Future<void> readLaunchTap() async {
    if (_hasReadLaunchTap) return;
    _hasReadLaunchTap = true;
    await init();
    final launch = await _notificationsPlugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      _openTapped(response);
    }
  }

  // ── 모임 알림 ──────────────────────────────────────────────
  // 채널 ID는 서버의 send-push가 보내는 값과 같아야 한다.
  static const _groupChannelId = 'group_channel';
  static const _groupChannelName = '모임 알림';
  static const _groupChannelDescription = '가입 신청과 승인, 모임 시작을 알려주는 채널이에요.';

  NotificationDetails _groupDetails(GroupNotice notice) => NotificationDetails(
        android: const AndroidNotificationDetails(
          _groupChannelId,
          _groupChannelName,
          channelDescription: _groupChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          threadIdentifier: notice.groupId,
        ),
      );

  Future<void> showGroupNotice(
    GroupNotice notice, {
    required String title,
    required String body,
  }) async {
    await init();
    await _notificationsPlugin.show(
      id: _firstGroupNoticeId + DateTime.now().millisecondsSinceEpoch % 1000000,
      title: title,
      body: body,
      payload: notice.payload,
      notificationDetails: _groupDetails(notice),
    );
  }

  Future<void> scheduleMeetStart(
    int index,
    GroupNotice notice, {
    required String title,
    required String body,
    required DateTime at,
  }) async {
    await init();
    await _notificationsPlugin.zonedSchedule(
      id: _firstMeetStartId + index,
      title: title,
      body: body,
      payload: notice.payload,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: _groupDetails(notice),
      androidScheduleMode: await _androidScheduleMode(),
    );
  }

  Future<void> cancelMeetStarts() async {
    await init();
    for (final request
        in await _notificationsPlugin.pendingNotificationRequests()) {
      final index = request.id - _firstMeetStartId;
      if (index >= 0 && index < maxMeetStarts) {
        await cancelNotification(request.id);
      }
    }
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
      channelDescription: '집중 시간 및 휴식 시간 종료 알림 채널이에요.',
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
        id: id, title: title, body: body, notificationDetails: platformDetails);
  }

  /// 남은 시간을 세는 알림. iOS 알림은 시간을 셀 수 없고 잠금화면의
  /// Live Activity가 같은 일을 하므로 Android에만 띄운다.
  Future<void> showOngoingTimerNotification({
    required int id,
    required String title,
    required String body,
    required Duration remaining,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await init();
    final int targetEpoch =
        DateTime.now().add(remaining).millisecondsSinceEpoch;

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'timer_ongoing_channel',
      '진행 중인 타이머',
      channelDescription: '백그라운드에서 진행 상태를 표시해요.',
      importance: Importance.low,
      priority: Priority.low,
      showWhen: true,
      usesChronometer: true,
      chronometerCountDown: true,
      when: targetEpoch,
      ongoing: true,
      onlyAlertOnce: true,
      // 앱이 멈춰 있어도 종료 시각에 사라지게 해 음수로 세지 않게 한다.
      timeoutAfter: remaining.inMilliseconds,
    );

    await _notificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(android: androidDetails),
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
    await _scheduleAt(
      id: id,
      title: title,
      body: body,
      date: tz.TZDateTime.now(tz.local).add(delay),
    );
  }

  Future<void> _scheduleAt({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime date,
    DateTimeComponents? repeat,
  }) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'timer_channel_schedule',
      '예약 타이머 알림',
      channelDescription: '예약된 타이머 종료 알림 채널이에요.',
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
      id: id,
      title: title,
      body: body,
      scheduledDate: date,
      matchDateTimeComponents: repeat,
      notificationDetails: platformDetails,
      androidScheduleMode: scheduleMode,
    );
  }

  Future<void> scheduleMorningReminder({
    required String title,
    required String body,
    int hour = 8,
  }) async {
    await init();
    final date = await _nextMorning(hour);
    await cancelNotification(morningReminderId);
    await _scheduleAt(
      id: morningReminderId,
      title: title,
      body: body,
      date: date,
      repeat: DateTimeComponents.time,
    );
  }

  // tz.local의 기본값은 UTC다. 기기 시간대를 넘겨야 시차가 바뀌어도
  // 매일 같은 현지 시각에 울린다.
  Future<tz.TZDateTime> _nextMorning(int hour) async {
    const channel = MethodChannel('com.beomseok.moldo/time_zone');
    final next = nextMorningReminderTime(now: DateTime.now(), hour: hour);
    try {
      final name = await channel.invokeMethod<String>('identifier');
      final location = tz.timeZoneDatabase.locations[name];
      if (location != null) {
        return tz.TZDateTime(location, next.year, next.month, next.day, hour);
      }
    } on MissingPluginException {
      // 시간대 채널이 없는 기기에서도 다음 알림의 절대 시각은 지킨다.
    } on PlatformException catch (error) {
      debugPrint('[MorningReminder] 시간대 조회 실패: $error');
    }
    return tz.TZDateTime.from(next, tz.UTC);
  }

  // ── 집중↔휴식 전환 "알람 스타일" 알림 ──────────────────────────
  // 알람 채널/볼륨(USAGE_ALARM), 진동 패턴, 잠금화면 풀스크린으로 알람처럼 울린다.
  AndroidNotificationDetails _alarmAndroidDetails() {
    return AndroidNotificationDetails(
      'timer_alarm_channel',
      '타이머 전환 알람',
      channelDescription: '집중·휴식 전환을 알람처럼 알려주는 채널이에요.',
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
    await _notificationsPlugin.show(
        id: id, title: title, body: body, notificationDetails: platformDetails);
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
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.now(tz.local).add(delay),
      notificationDetails: platformDetails,
      androidScheduleMode: scheduleMode,
    );
  }

  /// 실시간(진행 중) 알림을 위한 OS 알림 권한 요청.
  /// 허용되면 true, 거부/미지원이면 false 반환.
  ///
  /// [exactAlarms]가 true면 Android에서 "알람 및 리마인더" 설정도 연다.
  Future<bool> requestPermissions({bool exactAlarms = true}) async {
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
      if (exactAlarms) await androidImpl.requestExactAlarmsPermission();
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
    await _notificationsPlugin.cancel(id: id);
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

  /// 예약한 알림이 정한 시각에 울리는지. Android에서 "알람 및 리마인더"를
  /// 허용하지 않으면 시스템이 알림을 늦춘다.
  Future<bool> canScheduleExactAlarms() async {
    await init();
    final androidImpl =
        _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return true;
    return await androidImpl.canScheduleExactNotifications() ?? false;
  }

  /// 권한이 있어도 iOS가 예약을 받지 않는 상태인지 확인한다.
  ///
  /// 기기를 켠 직후에 설치한 앱은 알림 대상에서 빠져 예약이 거부될 수 있다.
  /// 플러그인은 이 오류를 돌려주지 않으므로 하나를 예약해 등록되는지 본다.
  Future<bool> acceptsScheduledAlarms() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    await init();
    try {
      await _notificationsPlugin.zonedSchedule(
        id: _scheduleProbeId,
        scheduledDate: tz.TZDateTime.now(tz.local).add(const Duration(days: 1)),
        notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      final pending = await _notificationsPlugin.pendingNotificationRequests();
      return pending.any((request) => request.id == _scheduleProbeId);
    } on PlatformException {
      return false;
    } finally {
      await _notificationsPlugin.cancel(id: _scheduleProbeId);
    }
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    return await canScheduleExactAlarms()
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
  final today = DateTime(now.year, now.month, now.day, hour);
  if (today.isAfter(now)) return today;
  // 일광 절약 시간이 바뀌는 날에는 24시간 뒤가 같은 시각이 아니다.
  return DateTime(now.year, now.month, now.day + 1, hour);
}
