import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';
import 'package:moldo/ui/timer/timer_screen.dart';

void main() {
  final uid = currentUserUid;
  Box<dynamic> settings() => Hive.box<dynamic>('settings_$uid');

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await settle(tester);
  }

  Future<SocialService> prepare(
    WidgetTester tester,
    Map<String, int> groups,
  ) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    for (final name in [
      'dexterous.com/flutter/local_notifications',
      'plugins.flutter.io/shared_preferences',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => call.method == 'getAll' ? <String, Object>{} : true,
      );
    }
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter(), override: true);
    }
    final boxes = [
      await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0)),
      await Hive.openBox<StudyData>(uid, bytes: Uint8List(0)),
      await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0)),
    ];
    for (final box in boxes) {
      await box.clear();
    }
    await UserSession.open(uid);
    await settings().put('notification_permission_prompted', true);
    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    for (final MapEntry(key: id, value: seconds) in groups.entries) {
      await service.createGroup(MoldoGroup.fromMap({
        'groupId': id,
        'groupName': '모임 $id',
        'category': '개발',
        'members': [uid],
        'createdAt': DateTime.now().toIso8601String(),
        'targetStudySeconds': seconds,
        'bossMaxHp': 1,
        'bossCurrentHp': 1,
        'bossRewardGems': 100,
      }));
    }
    return service;
  }

  Future<void> openTimer(WidgetTester tester) async {
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'assets/translations',
      startLocale: const Locale('ko'),
      assetLoader: const _KoreanFile(),
      child: Builder(
        builder: (context) => MaterialApp(
          theme: SegaAppTheme.light(),
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          home: TimerScreen(
            totalStudyTime: Duration.zero,
            minBreakTime: Duration.zero,
            maxBreakTime: Duration.zero,
            presetType: 'study',
            onMyPage: () {},
            onGarden: () {},
            onStudyStart: (_, __, ___, ____) {},
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  // 화면을 내리고, 화면이 걸어 둔 타이머가 끝나게 둔다.
  Future<void> closeTimer(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  /// 저장된 시각을 10분 앞당겨 다시 열면 10분 집중한 것과 같다.
  Future<void> focusTenMinutes(WidgetTester tester) async {
    await closeTimer(tester);
    final saved = Map<dynamic, dynamic>.from(
        settings().get('active_timer_session_v1') as Map);
    final timer = Map<dynamic, dynamic>.from(saved['timer'] as Map);
    for (final key in ['savedAt', 'deadline']) {
      timer[key] = DateTime.parse(timer[key] as String)
          .subtract(const Duration(minutes: 10))
          .toIso8601String();
    }
    await settings().put('active_timer_session_v1', {...saved, 'timer': timer});
    await openTimer(tester);
  }

  Future<MoldoGroup> groupOf(SocialService service, String id) async =>
      (await service.getMyGroupsStream(uid).first)
          .singleWhere((group) => group.groupId == id);

  Future<void> focusWithShortGroup(
    WidgetTester tester, {
    required String id,
    required int seconds,
  }) async {
    final service = await prepare(tester, {id: seconds});
    var mates = <MateStatus>[];
    final watch = service
        .getGroupMembersStatusStream([uid]).listen((value) => mates = value);
    await openTimer(tester);

    await tap(tester, '목표 선택');
    expect(find.text('가입한 모임이 없습니다.'), findsNothing);
    expect(find.text('모임 $id'), findsNWidgets(2));
    expect(find.text(seconds == 0 ? '자유 집중' : '10분'), findsOneWidget);
    await tap(tester, '모임 $id');
    await tap(tester, '집중 시작');
    expect(
      mates.single.statusMessage,
      seconds == 0 ? '집중 중' : '10분 목표로 집중 중',
    );

    await focusTenMinutes(tester);
    expect(
      find.textContaining('목표 시간 달성도'),
      seconds == 0 ? findsNothing : findsOneWidget,
    );
    expect(
      find.text('자유 집중'),
      seconds == 0 ? findsOneWidget : findsNothing,
    );
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');

    expect(find.text('모임 $id'), findsOneWidget);
    expect(find.text('+0'), findsOneWidget);
    expect(find.text('+10'), findsNWidgets(2));
    if (seconds == 0) {
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('남음'), findsNothing);
      expect(
        find.textContaining(RegExp(r'^10분( \d+초)?$')),
        findsOneWidget,
      );
    }

    final group = await groupOf(service, id);
    expect(group.checkedInMembers, [uid]);
    expect(group.guestbook.single['message'], endsWith('출석 완료! 🌱'));
    expect(group.bossCurrentHp, 1);
    expect(settings().get('moldo_gems', defaultValue: 0), 0);
    expect(mates.single.groupFocusSeconds?[id], greaterThanOrEqualTo(600));

    await tap(tester, '확인');
    await closeTimer(tester);
    // 취소는 가짜 시간 안에서 끝나지 않아 기다리지 않는다.
    unawaited(watch.cancel());
    await service.deleteGroup(id);
  }

  /// 밀린 출석을 다시 보내도 15분 이상 모임만 5젬을 받는다.
  Future<void> resendAttendance(WidgetTester tester) async {
    final service = await prepare(tester, {'free': 0, 'hour': 3600});
    final day = DateTime.now().toIso8601String().substring(0, 10);
    await settings().put('attendance_outbox_v1_s1', {
      'groupIds': ['free', 'hour'],
      'attendanceDay': day,
    });

    await openTimer(tester);

    expect((await groupOf(service, 'free')).checkedInMembers, [uid]);
    expect((await groupOf(service, 'hour')).checkedInMembers, [uid]);
    expect(settings().get('moldo_gems'), 5);
    expect(settings().containsKey('attendance_outbox_v1_s1'), isFalse);
    await closeTimer(tester);
    await service.deleteGroup('free');
    await service.deleteGroup('hour');
  }

  /// 기본 목표를 다 채워 추천이 없는 날에도 지난번의 짧은 모임을 따르지 않는다.
  Future<void> quickStartAfterShortGroup(WidgetTester tester) async {
    final service = await prepare(tester, {'free': 0});
    await Hive.box<StudyData>(uid).add(StudyData(
      date: DateTime.now().toIso8601String().substring(0, 10),
      totalStudyTime: '03:00:00',
      targetedStudyTime: '02:00:00',
      totalBreakTime: '00:00:00',
      studyAndBreakTime: const [],
    ));
    await settings().put('last_session_start_choice_v1', {
      'selectedGoalId': 'group:free',
      'targetGroupIds': ['free'],
    });

    await openTimer(tester);
    await tap(tester, '바로 시작');

    final saved = settings().get('active_timer_session_v1') as Map;
    expect((saved['primaryGoal'] as Map)['id'], 'default');
    await closeTimer(tester);
    await service.deleteGroup('free');
  }

  Future<void> addRecordToday(int minutes, int targetMinutes) =>
      Hive.box<StudyData>(uid).add(StudyData(
        date: DateTime.now().toIso8601String().substring(0, 10),
        totalStudyTime: Duration(minutes: minutes).toString(),
        targetedStudyTime: Duration(minutes: targetMinutes).toString(),
        totalBreakTime: Duration.zero.toString(),
        studyAndBreakTime: const [],
      ));

  /// 목표가 있는 집중을 한 날에도 목표 없는 집중은 따로 남고 모임방 시간에는 더해진다.
  Future<void> freeFocusAfterGoal(WidgetTester tester) async {
    final service = await prepare(tester, {'free': 0});
    await addRecordToday(50, 60);
    var mates = <MateStatus>[];
    final watch = service
        .getGroupMembersStatusStream([uid]).listen((value) => mates = value);
    await openTimer(tester);

    await tap(tester, '목표 선택');
    await tap(tester, '모임 free');
    await tap(tester, '집중 시작');
    // 자유 집중만 시작해도 그날의 목표가 남는다.
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(settings().get('user_target_goal_day_v1_$today'), 7200);
    await focusTenMinutes(tester);
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');

    expect(
      Hive.box<StudyData>(uid).values.map((item) => item.targetedStudyTime),
      ['1:00:00.000000', '0:00:00.000000'],
    );
    expect(mates.single.todayFocusMinutes, 60);
    expect(mates.single.weeklyFocusMinutes?.last, 60);

    await tap(tester, '확인');
    await closeTimer(tester);
    unawaited(watch.cancel());
    await service.deleteGroup('free');
  }

  /// 먼저 한 목표 없는 60분은 기본 목표 2시간의 달성률에 들어가지 않는다.
  Future<void> goalFocusAfterFree(WidgetTester tester) async {
    await prepare(tester, {});
    await addRecordToday(60, 0);
    await openTimer(tester);

    await tap(tester, '바로 시작');
    await focusTenMinutes(tester);
    expect(find.textContaining('목표 시간 달성도: 8.'), findsOneWidget);
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');
    expect(find.text('8%'), findsOneWidget);

    await tap(tester, '확인');
    await closeTimer(tester);
  }

  /// 집중 중에 바꾼 하루 목표는 달성도와 결과에 쓰지 않고 다음 집중부터 쓴다.
  Future<void> changeGoalWhileFocusing(
    WidgetTester tester, {
    required int savedMinutes,
    required int from,
    required ({int seconds, String label}) to,
    required String percent,
    required String nextPercent,
  }) async {
    void expectAchievement(String percent) =>
        expect(find.textContaining('목표 시간 달성도: $percent.'), findsOneWidget);

    await prepare(tester, {});
    await settings().put('user_target_goal_seconds', from);
    await addRecordToday(savedMinutes, from ~/ 60);
    await openTimer(tester);
    await tap(tester, '바로 시작');
    await focusTenMinutes(tester);
    await MyPageViewModel().setUserTargetGoal(to.seconds);

    // 화면을 다시 열어 이어도 시작할 때의 목표를 지킨다.
    await closeTimer(tester);
    await openTimer(tester);
    expectAchievement(percent);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(settings().get('user_target_goal_day_v1_$today'), to.seconds);

    await tap(tester, '중단');
    await tap(tester, '타이머 종료');
    expect(find.text('$percent%'), findsOneWidget);
    await tap(tester, '확인');
    final goalCard = find
        .ancestor(of: find.text('오늘 총 목표'), matching: find.byType(Column))
        .first;
    expect(
      find.descendant(of: goalCard, matching: find.text(to.label)),
      findsOneWidget,
    );

    await tap(tester, '바로 시작');
    await focusTenMinutes(tester);
    expectAchievement(nextPercent);
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');
    await tap(tester, '확인');
    await closeTimer(tester);
  }

  /// 자정을 넘긴 집중은 그날이나 오늘의 목표가 바뀌어도 시작할 때의 목표로 센다.
  Future<void> recoverAfterMidnight(WidgetTester tester) async {
    await prepare(tester, {});
    await settings().put('user_target_goal_seconds', 3600);
    await openTimer(tester);
    await tap(tester, '바로 시작');

    final yesterday = DateTime.now()
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    await settings().putAll({
      'active_timer_session_v1': {
        ...settings().get('active_timer_session_v1') as Map,
        'rewardDay': yesterday,
      },
      'user_target_goal_day_v1_$yesterday': 1200,
      'user_target_goal_seconds': 10800,
    });
    await focusTenMinutes(tester);

    expect(find.textContaining('목표 시간 달성도: 16.'), findsOneWidget);
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');
    expect(find.text('17%'), findsOneWidget);
    expect(Hive.box<StudyData>(uid).values.single.date, yesterday);
    expect(settings().get('user_target_goal_day_v1_$yesterday'), 1200);

    await tap(tester, '확인');
    await closeTimer(tester);
  }

  /// 모임으로 집중할 때의 달성도는 모임 목표가 아니라 시작할 때의 내 하루 목표로 센다.
  Future<void> groupFocusByDailyGoal(WidgetTester tester) async {
    void expectAchievement(String percent) =>
        expect(find.textContaining('목표 시간 달성도: $percent.'), findsOneWidget);
    Future<void> focusWithGroup() async {
      await tap(tester, '목표 선택');
      await tap(tester, '모임 ten');
      await tap(tester, '집중 시작');
      await focusTenMinutes(tester);
    }

    Future<void> finish() async {
      await tap(tester, '중단');
      await tap(tester, '타이머 종료');
    }

    final service = await prepare(tester, {'ten': 600});
    await settings().put('user_target_goal_seconds', 3600);
    await openTimer(tester);
    await focusWithGroup();
    expectAchievement('16');
    await finish();
    // 완료 창과 출석은 모임 목표를 따른다.
    expect(find.text('100%'), findsOneWidget);
    expect((await groupOf(service, 'ten')).checkedInMembers, [uid]);
    await tap(tester, '확인');

    await addRecordToday(40, 60);
    await focusWithGroup();
    expectAchievement('100');
    // 집중 중에 바꾼 하루 목표는 닫았다 열어도 다음 집중부터 쓴다.
    await MyPageViewModel().setUserTargetGoal(7200);
    await closeTimer(tester);
    await openTimer(tester);
    expectAchievement('100');
    await finish();
    await tap(tester, '확인');
    await focusWithGroup();
    expectAchievement('58');

    // 자정을 넘기면 시작한 날의 집중만 세고, 목표는 시작할 때의 것이다.
    final yesterday = DateTime.now()
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    await closeTimer(tester);
    await settings().putAll({
      'active_timer_session_v1': {
        ...settings().get('active_timer_session_v1') as Map,
        'rewardDay': yesterday,
      },
      'user_target_goal_day_v1_$yesterday': 1200,
      'user_target_goal_seconds': 10800,
    });
    await openTimer(tester);
    expectAchievement('8');
    await finish();
    await tap(tester, '확인');
    await closeTimer(tester);
    await service.deleteGroup('ten');
  }

  // 세션 저장소의 대기열이 전역이라, 가짜 시간을 나누지 않게 한 테스트에서 잇는다.
  testWidgets('짧은 모임은 골라서 집중하면 시간과 출석만 남고 젬은 없다', (tester) async {
    await focusWithShortGroup(tester, id: 'free', seconds: 0);
    await focusWithShortGroup(tester, id: 'ten', seconds: 600);
    await resendAttendance(tester);
    await quickStartAfterShortGroup(tester);
    await freeFocusAfterGoal(tester);
    await goalFocusAfterFree(tester);
    await changeGoalWhileFocusing(
      tester,
      savedMinutes: 50,
      from: 7200,
      to: (seconds: 3600, label: '1시간'),
      percent: '50',
      nextPercent: '116',
    );
    await changeGoalWhileFocusing(
      tester,
      savedMinutes: 40,
      from: 3600,
      to: (seconds: 7200, label: '2시간'),
      percent: '83',
      nextPercent: '50',
    );
    await recoverAfterMidnight(tester);
    await groupFocusByDailyGoal(tester);
  });
}

class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
