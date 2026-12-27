import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => true,
  );

  group('home widget expression state', () {
    final lastUse = DateTime.utc(2026, 9, 1, 12);

    test('uses exact elapsed-time mood boundaries', () {
      expect(
        resolveHomeWidgetMood(
          now: lastUse
              .add(const Duration(hours: 24) - const Duration(microseconds: 1)),
          lastForegroundAt: lastUse,
        ),
        HomeWidgetMood.normal,
      );
      expect(
        resolveHomeWidgetMood(
          now: lastUse.add(const Duration(hours: 24)),
          lastForegroundAt: lastUse,
        ),
        HomeWidgetMood.waiting,
      );
      expect(
        resolveHomeWidgetMood(
          now: lastUse.add(const Duration(days: 3)),
          lastForegroundAt: lastUse,
        ),
        HomeWidgetMood.sleepy,
      );
      expect(
        resolveHomeWidgetMood(
          now: lastUse.add(const Duration(days: 7)),
          lastForegroundAt: lastUse,
        ),
        HomeWidgetMood.asleep,
      );
    });

    test('happy is bounded to one hour and transitions are deterministic', () {
      final returnedAt = lastUse.add(const Duration(days: 8));
      final happyUntil = returnedAt.add(const Duration(hours: 1));
      expect(
        resolveHomeWidgetMood(
          now: happyUntil.subtract(const Duration(microseconds: 1)),
          lastForegroundAt: returnedAt,
          happyUntil: happyUntil,
        ),
        HomeWidgetMood.happy,
      );
      expect(
        resolveHomeWidgetMood(
          now: happyUntil,
          lastForegroundAt: returnedAt,
          happyUntil: happyUntil,
        ),
        HomeWidgetMood.normal,
      );
      expect(
        homeWidgetMoodTransitions(
          now: lastUse,
          lastForegroundAt: lastUse,
        ),
        [
          lastUse.add(const Duration(hours: 24)),
          lastUse.add(const Duration(days: 3)),
          lastUse.add(const Duration(days: 7)),
        ],
      );
    });

    test('expression asset contract is level bounded and normal uses base', () {
      expect(
        homeWidgetExpressionAsset(3, HomeWidgetMood.waiting),
        'assets/avatar/expressions/3_waiting.png',
      );
      expect(
        homeWidgetExpressionAsset(99, HomeWidgetMood.asleep),
        'assets/avatar/expressions/5_asleep.png',
      );
      expect(
        homeWidgetExpressionAsset(1, HomeWidgetMood.normal),
        'assets/avatar/base/base_lv1.png',
      );
    });
  });

  group('IosHomeWidgetSnapshot', () {
    test('aggregates today and each of the latest seven calendar days', () {
      final snapshot = IosHomeWidgetSnapshot.build(
        now: DateTime(2026, 9, 12, 18, 30),
        nickname: '  몰두러  ',
        goalSeconds: 7200,
        studies: [
          _study('2026-09-12', const Duration(minutes: 25)),
          _study('2026-09-12', const Duration(minutes: 35)),
          _study('2026-09-10', const Duration(hours: 2)),
          _study('2026-09-05', const Duration(hours: 9)),
        ],
      );

      expect(snapshot.nickname, '몰두러');
      expect(snapshot.todayFocusedSeconds, 3600);
      expect(snapshot.goalSeconds, 7200);
      expect(snapshot.recentDays.map((day) => day.date), [
        '2026-09-06',
        '2026-09-07',
        '2026-09-08',
        '2026-09-09',
        '2026-09-10',
        '2026-09-11',
        '2026-09-12',
      ]);
      expect(snapshot.recentDays.map((day) => day.focusedSeconds), [
        0,
        0,
        0,
        0,
        7200,
        0,
        3600,
      ]);
    });

    test('시차가 바뀐 주에도 오늘까지 일곱 날짜를 한 번씩 보낸다', () {
      final snapshot = IosHomeWidgetSnapshot.build(
        now: DateTime(2026, 11, 3, 12),
        nickname: '사용자',
        goalSeconds: 1800,
        studies: [
          _study('2026-10-28', const Duration(seconds: 10)),
          _study('2026-11-03', const Duration(minutes: 30)),
        ],
      );

      expect(snapshot.recentDays.map((day) => day.date).toSet(), hasLength(7));
      expect(snapshot.recentDays.first.focusedSeconds, 10);
      expect(snapshot.todayFocusedSeconds, 1800);
    });

    test('daily goal progress does not depend on the order of goals', () {
      final sessions = [
        _study('2026-09-12', const Duration(minutes: 50))
          ..targetedStudyTime = const Duration(hours: 1).toString(),
        _study('2026-09-12', const Duration(minutes: 10))
          ..targetedStudyTime = const Duration(minutes: 10).toString(),
      ];
      for (final studies in [sessions, sessions.reversed]) {
        final snapshot = IosHomeWidgetSnapshot.build(
          now: DateTime(2026, 9, 12, 18),
          nickname: '몰두러',
          goalSeconds: 3600,
          studies: studies,
        );
        expect(snapshot.goalSeconds, 3600);
        expect(snapshot.recentDays.last.goalFocusedSeconds, 3600);
        expect(snapshot.recentDays.last.focusedSeconds, 3600);
      }
    });

    test('normalizes private and malformed values to safe widget defaults', () {
      final snapshot = IosHomeWidgetSnapshot.build(
        now: DateTime(2026, 9, 12),
        nickname: '   ',
        goalSeconds: -1,
        studies: [
          StudyData(
            date: 'not-a-day',
            totalStudyTime: 'broken',
            targetedStudyTime: '0:00:00',
            totalBreakTime: '0:00:00',
            studyAndBreakTime: const [],
          ),
        ],
      );

      expect(snapshot.nickname, '몰두 사용자');
      expect(snapshot.todayFocusedSeconds, 0);
      expect(snapshot.goalSeconds, 0);
      expect(snapshot.recentDays, hasLength(7));
    });
  });

  group('iOS widget synchronization', () {
    late Directory tempDirectory;
    late _FakeHomeWidgetPlatform platform;
    var now = DateTime.utc(2026, 9, 12, 12);

    setUp(() async {
      tempDirectory =
          await Directory.systemTemp.createTemp('ios_home_widget_test_');
      Hive.init(tempDirectory.path);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(StudyDataAdapter());
      }
      if (!Hive.isAdapterRegistered(1)) {
        Hive.registerAdapter(DurationAdapter());
      }
      platform = _FakeHomeWidgetPlatform();
      await IosHomeWidgetService.debugUsePlatform(platform, now: () => now);
    });

    tearDown(() async {
      await IosHomeWidgetService.debugDrain();
      await IosHomeWidgetService.debugResetPlatform();
      await Hive.close();
      await tempDirectory.delete(recursive: true);
    });

    test('initialization preserves retained data across reboot or app update',
        () async {
      platform.values.addAll({
        'has_data': true,
        'widget_uid': 'user-1',
        'nickname': '유지할 사용자',
        'last_foreground_at': '2026-09-10T12:00:00.000Z',
      });

      await IosHomeWidgetService.initialize();

      expect(platform.values['has_data'], isTrue);
      expect(platform.values['nickname'], '유지할 사용자');
      expect(platform.saveAttempts, isEmpty);
    });

    test('return after 24 hours publishes happy for exactly one hour',
        () async {
      await _createUser('user-1', nickname: '사용자');
      platform.values.addAll({
        'widget_uid': 'user-1',
        'last_foreground_at': '2026-09-11T12:00:00.000Z',
      });

      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: false,
      );

      expect(platform.values['last_foreground_at'], '2026-09-12T12:00:00.000Z');
      expect(platform.values['happy_until'], '2026-09-12T13:00:00.000Z');

      now = now.add(const Duration(minutes: 30));
      await IosHomeWidgetService.recordAppForeground();
      expect(platform.values['happy_until'], '2026-09-12T13:00:00.000Z',
          reason: 'Active use resets absence without extending bounded happy.');
    });

    test('account switch clears old mood identity and starts normal', () async {
      await _createUser('new-user', nickname: '새 사용자');
      platform.values.addAll({
        'has_data': true,
        'widget_uid': 'old-user',
        'last_foreground_at': '2026-09-01T00:00:00.000Z',
        'happy_until': '2026-09-12T04:00:00.000Z',
      });

      await IosHomeWidgetService.setActiveUser(
        uid: 'new-user',
        fallbackNickname: '새 사용자',
        renderAvatar: false,
      );

      expect(platform.values['widget_uid'], 'new-user');
      expect(platform.values['happy_until'], '');
      expect(platform.values['nickname'], '새 사용자');
    });

    test('홈 위젯에는 같은 날 기록을 합친 뒤 초로 바꿔 보낸다', () async {
      final studies = await _createUser('user-1', nickname: '사용자');
      await studies.addAll([
        _study('2026-09-11', const Duration(milliseconds: 900)),
        _study('2026-09-12',
            const Duration(minutes: 14, seconds: 45, milliseconds: 500)),
        _study('2026-09-12',
            const Duration(minutes: 15, seconds: 14, milliseconds: 500)),
      ]);

      await IosHomeWidgetService.setActiveUser(
          uid: 'user-1', renderAvatar: false);

      final days = jsonDecode(platform.values['recent_days'] as String) as List;
      expect(days.last['focusedSeconds'], 1800);
      expect(days[5]['focusedSeconds'], 0);
      expect(platform.values['today_focused_seconds'], 1800);
    });

    test('uses PersonalGoalStore migration when publishing a goal', () async {
      final settings = await Hive.openBox<dynamic>('settings_user-1');
      await settings.put('user_target_goal_minutes', 45);

      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자 1',
        renderAvatar: false,
      );

      expect(settings.get('user_target_goal_seconds'), 2700);
      expect(platform.values['goal_seconds'], 2700);
      expect(platform.values['has_data'], isTrue);
    });

    test('avatar snapshot uses only synchronously paintable images', () async {
      await _createUser('user-1', nickname: '사용자');
      await Hive.box<dynamic>('settings_user-1').put(
        'avatar_equipped_items_v1',
        {'head': 'head_sprout'},
      );

      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: true,
      );

      expect(platform.renderedWidgets.keys, {
        for (final mood in HomeWidgetMood.values)
          'moldo_widget_avatar_${mood.name}',
      });
      for (final snapshot in platform.renderedWidgets.values.cast<SizedBox>()) {
        final layers = snapshot.child! as Stack;
        expect(layers.children, hasLength(2));
        expect(
          layers.children,
          everyElement(isA<RawImage>()),
          reason: 'Every mood composite keeps the expression base and equipped '
              'decoration synchronously paintable.',
        );
      }
    });

    test('account switch prevents an in-flight old-user sync from publishing',
        () async {
      await _createUser('old-user', nickname: '이전 사용자');
      await _createUser('new-user', nickname: '새 사용자');
      await IosHomeWidgetService.setActiveUser(
        uid: 'old-user',
        fallbackNickname: '이전 사용자',
        renderAvatar: false,
      );

      platform.blockNextRead();
      final staleSync = IosHomeWidgetService.syncForUser(
        uid: 'old-user',
        fallbackNickname: '이전 사용자',
      );
      await platform.readStarted.future;
      final switchUser = IosHomeWidgetService.setActiveUser(
        uid: 'new-user',
        fallbackNickname: '새 사용자',
        renderAvatar: false,
      );
      platform.releaseRead();
      await Future.wait([staleSync, switchUser]);

      expect(platform.values['nickname'], '새 사용자');
      expect(platform.values['has_data'], isTrue);
      expect(
        platform.savedNicknames.where((value) => value == '이전 사용자'),
        hasLength(1),
        reason: 'Only the initial old-user activation may publish.',
      );
    });

    test('clear invalidates stale refreshes invoked after logout', () async {
      await _createUser('old-user', nickname: '비공개 사용자');
      await IosHomeWidgetService.setActiveUser(
        uid: 'old-user',
        fallbackNickname: '비공개 사용자',
        renderAvatar: false,
      );

      await IosHomeWidgetService.clearPrivateData();
      await IosHomeWidgetService.syncForUser(
        uid: 'old-user',
        fallbackNickname: '비공개 사용자',
      );

      expect(platform.values['has_data'], isFalse);
      expect(platform.values['nickname'], '');
    });

    test('save, render, and update errors do not escape synchronization',
        () async {
      await _createUser('user-1', nickname: '사용자');
      platform
        ..throwOnSave.add('goal_seconds')
        ..throwOnRender = true
        ..throwOnUpdate = true;

      await expectLater(
        IosHomeWidgetService.setActiveUser(
          uid: 'user-1',
          fallbackNickname: '사용자',
          renderAvatar: true,
        ),
        completes,
      );

      expect(
          platform.saveAttempts,
          containsAll(<String>[
            'has_data',
            'nickname',
            'today_focused_seconds',
            'goal_seconds',
            'recent_days',
            'avatar_path',
          ]));
      expect(platform.renderAttempts, HomeWidgetMood.values.length);
      expect(platform.updateAttempts, greaterThan(0));
    });

    test('optional settlement and equipment refresh does not await plugin work',
        () async {
      await _createUser('user-1', nickname: '사용자');
      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: false,
      );
      platform.blockNextRead();
      var callerContinued = false;

      IosHomeWidgetService.requestSyncForUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: true,
      );
      callerContinued = true;
      await platform.readStarted.future;

      expect(callerContinued, isTrue);
      expect(platform.renderAttempts, 0,
          reason: 'The plugin operation is still blocked before rendering.');
      platform.releaseRead();
      await IosHomeWidgetService.debugDrain();
    });

    test('timer goal change persists before its nonblocking widget refresh',
        () async {
      await _createUser('local_test_user', nickname: '사용자');
      await IosHomeWidgetService.setActiveUser(
        uid: 'local_test_user',
        fallbackNickname: '사용자',
        renderAvatar: false,
      );
      platform.blockNextRead();
      final viewModel = TimerViewModel();
      final goalChange = viewModel.changeTargetGoalSeconds(5400);

      try {
        await platform.readStarted.future;
        await goalChange.timeout(const Duration(seconds: 1));
        expect(
          Hive.box<dynamic>('settings_local_test_user')
              .get('user_target_goal_seconds'),
          5400,
        );
      } finally {
        platform.releaseRead();
        await IosHomeWidgetService.debugDrain();
        viewModel.dispose();
      }
      expect(platform.values['goal_seconds'], 5400);
    });

    test('nickname save completes while optional widget refresh is blocked',
        () async {
      await _createUser('user-1', nickname: '기존 이름');
      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '기존 이름',
        renderAvatar: false,
      );
      platform.blockNextRead();
      final viewModel = MyPageViewModel(
        userUid: () => 'user-1',
        socialServiceFactory: () => _SuccessfulProfileService(),
      );

      await viewModel.updateNickname('새 이름');

      expect(
        Hive.box<dynamic>('settings_user-1').get('nickname'),
        '새 이름',
      );
      platform.releaseRead();
      await IosHomeWidgetService.debugDrain();
      expect(platform.values['nickname'], '새 이름');
    });

    test('goal progress excludes focus without a goal but totals keep it',
        () async {
      final studies = await _createUser('user-1', nickname: '사용자');
      await studies.add(_study('2026-09-12', const Duration(minutes: 50)));
      await studies.add(
        _study('2026-09-12', const Duration(minutes: 10))
          ..targetedStudyTime = Duration.zero.toString(),
      );

      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: false,
      );

      final days =
          jsonDecode(platform.values['recent_days']! as String) as List;
      expect(days.last, {
        'date': '2026-09-12',
        'focusedSeconds': 3600,
        'goalFocusedSeconds': 3000,
      });
    });

    test('single study deletion requests a refreshed snapshot', () async {
      final studies = await _createUser('user-1', nickname: '사용자');
      await studies.add(_study(
        DateTime.now().toIso8601String().substring(0, 10),
        const Duration(minutes: 10),
      ));
      await studies.add(_study('2020-01-01', const Duration(minutes: 20)));
      await IosHomeWidgetService.setActiveUser(
        uid: 'user-1',
        fallbackNickname: '사용자',
        renderAvatar: false,
      );
      final updatesBeforeDeletion = platform.updateAttempts;

      await MyPageViewModel(userUid: () => 'user-1')
          .deleteItem(studies.keyAt(0));
      await IosHomeWidgetService.debugDrain();

      expect(studies.length, 1);
      expect(platform.values['today_focused_seconds'], 0);
      expect(platform.updateAttempts, greaterThan(updatesBeforeDeletion));
    });
  });

  group('iOS widget launch contract', () {
    test('accepts only the timer start-settings deep link', () {
      expect(
        isIosHomeWidgetStartSettingsUri(
          Uri.parse('moldo://timer/start-settings?homeWidget=true'),
        ),
        isTrue,
      );
      expect(
        isIosHomeWidgetStartSettingsUri(Uri.parse('moldo://timer/start')),
        isFalse,
      );
      expect(
        isIosHomeWidgetStartSettingsUri(
          Uri.parse('https://example.com/timer/start-settings'),
        ),
        isFalse,
      );
      expect(isIosHomeWidgetStartSettingsUri(null), isFalse);
    });
  });
}

Future<Box<StudyData>> _createUser(
  String uid, {
  required String nickname,
}) async {
  final settings = await Hive.openBox<dynamic>('settings_$uid');
  await settings.put('nickname', nickname);
  return Hive.openBox<StudyData>(uid);
}

StudyData _study(String day, Duration focused) => StudyData(
      date: day,
      totalStudyTime: focused.toString(),
      targetedStudyTime: const Duration(hours: 2).toString(),
      totalBreakTime: Duration.zero.toString(),
      studyAndBreakTime: [focused],
    );

final class _FakeHomeWidgetPlatform implements IosHomeWidgetPlatform {
  final Map<String, Object?> values = <String, Object?>{};
  final List<String> saveAttempts = <String>[];
  final List<String> savedNicknames = <String>[];
  final Set<String> throwOnSave = <String>{};
  int renderAttempts = 0;
  int updateAttempts = 0;
  bool throwOnRender = false;
  bool throwOnUpdate = false;
  final Map<String, Widget> renderedWidgets = <String, Widget>{};
  Completer<void>? _readGate;
  Completer<void> readStarted = Completer<void>();

  @override
  bool get isSupported => true;

  @override
  Stream<Uri?> get widgetClicked => const Stream<Uri?>.empty();

  void blockNextRead() {
    _readGate = Completer<void>();
    readStarted = Completer<void>();
  }

  void releaseRead() {
    final gate = _readGate;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  @override
  Future<String?> getString(String key) async {
    final gate = _readGate;
    if (gate != null) {
      if (!readStarted.isCompleted) readStarted.complete();
      await gate.future;
      _readGate = null;
    }
    return values[key] as String?;
  }

  @override
  Future<Uri?> initiallyLaunchedFromHomeWidget() async => null;

  @override
  Future<String> render(Widget widget, {required String key}) async {
    renderAttempts++;
    if (throwOnRender) throw StateError('render failed');
    renderedWidgets[key] = widget;
    return '/widget/avatar.png';
  }

  @override
  Future<void> save(String key, Object? value) async {
    saveAttempts.add(key);
    if (throwOnSave.contains(key)) throw StateError('$key failed');
    values[key] = value;
    if (key == 'nickname' && value is String && value.isNotEmpty) {
      savedNicknames.add(value);
    }
  }

  @override
  Future<void> setAppGroupId(String groupId) async {}

  @override
  Future<void> updateWidget({
    required String name,
    required String iOSName,
    required String androidName,
  }) async {
    updateAttempts++;
    if (throwOnUpdate) throw StateError('update failed');
  }
}

final class _SuccessfulProfileService implements SocialService {
  @override
  Future<void> updateUserProfile(
    String uid, {
    int? gems,
    int? exp,
    int? level,
    int? streak,
    String? lastSuccessDate,
    String? nickname,
    Map<String, String>? equippedAvatarItems,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
