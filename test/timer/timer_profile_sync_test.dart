import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

import '../data/service/fake_profile_server.dart';

const _uid = 'local_test_user';
const _outboxKey = 'profile_sync_outbox_v1';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => true,
  );

  const today = '2026-12-25';
  late Directory directory;
  late Box<dynamic> box;
  late FakeProfileServer server;
  late TimerViewModel timer;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('timer_profile_sync_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter(), override: true);
    }
    box = await Hive.openBox<dynamic>('settings_$_uid');
    await Hive.openBox<StudyData>(_uid);
    await rememberServerProfileState(box);
    server = FakeProfileServer({
      'gems': 1000,
      'level': 2,
      'exp': 100,
      'streak': 10,
      'lastSuccessDate': '2026-12-24',
    });
    timer = TimerViewModel(socialService: server);
    await timer.ready;
  });

  tearDown(() async {
    await timer.drainProfileSyncOutbox();
    await timer.loadSettings();
    timer.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> sync() => synchronizeUserProfileData(
        box: box,
        uid: _uid,
        socialNickname: null,
        socialService: server,
      );

  Future<void> finish(String settlementId) {
    timer.studyAndBreakTime = [const Duration(minutes: 25), Duration.zero];
    return timer.finishSession(
      settlementId: settlementId,
      rewardDay: today,
      goals: const [
        GoalRewardInput(
          identity: 'default',
          targetSeconds: 25 * 60,
          focusedSeconds: 25 * 60,
        ),
      ],
    );
  }

  Map<String, Object?> onServer() => {
        for (final key in const [
          'gems',
          'level',
          'exp',
          'streak',
          'lastSuccessDate',
        ])
          key: server.profile[key],
      };

  Map<String, Object?> merged() => {
        'gems': 1020,
        'level': 2,
        'exp': 125,
        'streak': 11,
        'lastSuccessDate': today,
      };

  test('서버 프로필을 읽기 전에 끝낸 집중은 보내지 않고, 늦게 읽으면 합쳐서 보낸다', () async {
    server.readGate = Completer<void>();
    final lateSync = sync();

    await finish('before-profile');
    expect(await timer.drainProfileSyncOutbox(), isTrue);
    expect(server.updates, isEmpty);
    expect(box.containsKey(_outboxKey), isTrue);

    server.readGate!.complete();
    await lateSync;
    expect(onServer(), merged());

    // 읽기 전에 만든 대기열이 남아 있어도 예전 값으로 덮어쓰지 않는다.
    expect(await timer.drainProfileSyncOutbox(), isTrue);
    expect(box.containsKey(_outboxKey), isFalse);
    expect(onServer(), merged());
  });

  test('읽기 전에 끝낸 세션을 다시 정산해도 서버 값이 내려가지 않는다', () async {
    await finish('interrupted');
    await sync();

    await finish('interrupted');
    await timer.drainProfileSyncOutbox();

    expect(onServer(), merged());
  });
}
