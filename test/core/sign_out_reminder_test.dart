import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/account_service.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/service/fake_profile_server.dart';

const _uid = '4d2583da-8de4-49d3-9cd1-37a9a74f55bd';
const _evening = 301;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final messenger = binding.defaultBinaryMessenger;
  late Directory directory;
  late Map<int, Object?> pending;
  late _HeldTimer timer;
  Completer<void>? scheduling;
  Completer<void>? release;

  setUp(() async {
    pending = {};
    scheduling = release = null;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        final args = call.arguments;
        switch (call.method) {
          case 'zonedSchedule':
            scheduling?.complete();
            await release?.future;
            pending[(args as Map)['id'] as int] = args;
          case 'cancel':
            pending.remove((args as Map)['id']);
        }
        return true;
      },
    );
    directory = await Directory.systemTemp.createTemp('sign_out_reminder_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter(), override: true);
    }
    // 테스트에서는 서버에 닿지 않아, 오프라인에서 로그아웃하는 길과 같다.
    await Supabase.initialize(
      url: 'http://localhost',
      publishableKey: 'test',
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        localStorage: _SignedInStorage(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
    isBackendReady = true;
    await pumpEventQueue();
    expect(currentUserUid, _uid);
    timer = _HeldTimer();
    await timer.ready;
  });

  tearDown(() async {
    await timer.drainProfileSyncOutbox();
    await timer.loadSettings();
    timer.dispose();
    isBackendReady = false;
    await Supabase.instance.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> finishFocus() {
    timer.studyAndBreakTime = [const Duration(minutes: 25), Duration.zero];
    return timer.finishSession(
      settlementId: 'evening',
      rewardDay: timer.formatDate(DateTime.now()),
      goals: const [],
    );
  }

  test('앞의 알림이 늦어도, 마치고 바로 다시 시작하면 저녁 알림이 남지 않는다', () async {
    scheduling = Completer<void>();
    release = Completer<void>();
    final morning = prepareMorningReminder(
      Hive.box<dynamic>('settings_$_uid'),
      goalTitle: '아침 독서',
      focusSeconds: 1500,
    );
    await scheduling!.future;
    scheduling = null;

    await finishFocus();
    timer.startStudy();
    await pumpEventQueue();
    release!.complete();
    await morning;
    await pumpEventQueue(times: 200);

    expect(pending.keys, [NotificationManager.morningReminderId]);
  });

  for (final (name, leave) in <(String, Future<void> Function())>[
    ('로그아웃', AccountService.signOut),
    (
      '탈퇴',
      () => AccountService.deleteAccount(
            deleteRemote: () async {},
            eraseLocal: (_) async {},
            clearWidget: () async {},
          ),
    ),
  ]) {
    group('$name하면', () {
      test('아침과 저녁 알림만 지우고 나머지 예약은 남는다', () async {
        scheduling = Completer<void>();
        await finishFocus();
        await scheduling!.future;
        await pumpEventQueue();
        expect(pending.keys, [_evening]);
        pending.addAll({
          NotificationManager.morningReminderId: null,
          NotificationManager.backgroundFocusCompleteId: null,
        });

        await leave();

        expect(currentUserUid, isNot(_uid));
        expect(pending.keys, [NotificationManager.backgroundFocusCompleteId]);
      });

      test('그때 예약하던 저녁 알림도 남지 않는다', () async {
        scheduling = Completer<void>();
        release = Completer<void>();
        final finishing = finishFocus();
        await scheduling!.future;
        final leaving = leave();
        await pumpEventQueue();
        release!.complete();
        await finishing;
        await leaving;
        await pumpEventQueue();

        expect(pending, isEmpty);
      });

      test('정산이 늦게 끝나도 저녁 알림을 되살리지 않는다', () async {
        timer.release = Completer<void>();
        final finishing = finishFocus();
        await timer.reached.future;
        await leave();
        scheduling = Completer<void>();
        timer.release!.complete();
        await finishing;
        await Future.any([scheduling!.future, pumpEventQueue(times: 200)]);

        expect(scheduling!.isCompleted, isFalse);
        expect(pending, isEmpty);
      });
    });
  }

  test('앞선 알림 작업이 멈춰 있어도 탈퇴하면 기기 기록을 지운다', () async {
    scheduling = Completer<void>();
    release = Completer<void>();
    await finishFocus();
    await scheduling!.future;
    final erased = Completer<String>();
    final leaving = AccountService.deleteAccount(
      deleteRemote: () async {},
      eraseLocal: (uid) async {
        if (!erased.isCompleted) erased.complete(uid);
      },
      clearWidget: () async {},
    );
    await Future.any([erased.future, pumpEventQueue(times: 200)]);
    expect(erased.isCompleted, isTrue);
    expect(await erased.future, _uid);

    release!.complete();
    await leaving;
    expect(pending, isEmpty);
  });

  test('줄 서 있던 알림 작업이 탈퇴한 뒤에 끝나도 기기 설정은 비어 있다', () async {
    scheduling = Completer<void>();
    release = Completer<void>();
    await finishFocus();
    await scheduling!.future;
    scheduling = null;
    final settings = Hive.box<dynamic>('settings_$_uid');
    final morning = prepareMorningReminder(
      settings,
      goalTitle: '아침 독서',
      focusSeconds: 1500,
    );
    final erased = Completer<void>();
    final leaving = AccountService.deleteAccount(
      deleteRemote: () async {},
      eraseLocal: (uid) async {
        await UserSession.erase(uid);
        if (!erased.isCompleted) erased.complete();
      },
      clearWidget: () async {},
    );
    await erased.future;

    release!.complete();
    await morning;
    await leaving;
    expect(settings.keys, isEmpty);
    expect(pending, isEmpty);
  });
}

/// [release]가 있으면 기록을 저장하기 직전에 멈춰 기다린다.
class _HeldTimer extends TimerViewModel {
  _HeldTimer() : super(socialService: FakeProfileServer());

  final reached = Completer<void>();
  Completer<void>? release;

  @override
  Future<void> saveStudyData(
    StudyData data, {
    required String settlementId,
  }) async {
    reached.complete();
    await release?.future;
    await super.saveStudyData(data, settlementId: settlementId);
  }
}

class _SignedInStorage extends LocalStorage {
  const _SignedInStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => true;

  @override
  Future<String?> accessToken() async {
    final expiresAt =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    final claims = base64Url.encode(
      utf8.encode(jsonEncode({'exp': expiresAt, 'sub': _uid})),
    );
    return jsonEncode({
      'access_token': 'any.$claims.any',
      'expires_in': 3600,
      'refresh_token': 'refresh',
      'token_type': 'bearer',
      'user': {
        'id': _uid,
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'aud': '',
        'created_at': '2026-12-01T00:00:00Z',
      },
    });
  }

  @override
  Future<void> persistSession(String persistSessionString) async {}

  @override
  Future<void> removePersistedSession() async {}
}
