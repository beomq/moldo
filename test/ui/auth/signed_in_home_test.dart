import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/legacy_account_importer.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';
import 'package:moldo/timer/streak.dart';
import 'package:moldo/ui/auth/signed_in_home.dart';

import '../../data/service/fake_profile_server.dart';

const _today = '2026-12-25';

/// 다른 기기에서 쌓아 둔 서버 기록.
const _serverProgress = <String, dynamic>{
  'nickname': '서버 이름',
  'gems': 1000,
  'exp': 100,
  'level': 2,
  'streak': 10,
  'lastSuccessDate': '2026-12-24',
};

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('signed_in_home_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    Hive.registerAdapter(DurationAdapter(), override: true);
    // 위젯 테스트의 가짜 시계 안에서는 파일을 열 수 없어 미리 열어 둔다.
    await Hive.openBox<dynamic>('legacy_account_claims_v1');
    // 설정 저장소는 화면이 쓰는 동안에도 끝나도록 메모리에 둔다.
    for (final uid in const ['user-a', 'user-b']) {
      await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
    }
    await UserSession.open('user-b');
    await UserSession.open('user-a');
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Widget home(
    String uid, {
    Future<void> Function()? sync,
    Duration? timeout,
    LegacyAccountImporter? importer,
  }) =>
      MaterialApp(
        home: SignedInHome(
          key: ValueKey(uid),
          uid: uid,
          importer: importer ?? LegacyAccountImporter(directory: directory),
          syncProfile: sync ?? () async {},
          firstSyncTimeout: timeout ?? const Duration(milliseconds: 100),
          child: const Text('앱 본문'),
        ),
      );

  Box<dynamic> settings() => Hive.box<dynamic>('settings_user-a');

  /// 앱을 새로 켠다. 첫 서버 확인은 [server]와 실제 동기화 코드로 한다.
  Future<void> launch(WidgetTester tester, FakeProfileServer server) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      home(
        'user-a',
        sync: () async {
          await synchronizeUserProfileData(
            box: settings(),
            uid: 'user-a',
            socialNickname: null,
            socialService: server,
          );
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('앱 본문'), findsOneWidget);
  }

  /// 25분 목표를 채워 젬 20, EXP 25를 번다.
  Future<void> focus(String id) async {
    final box = settings();
    await RewardLedgerRepository().settle(
      box: box,
      input: RewardSettlementInput(
        rewardDay: _today,
        settlementId: id,
        cumulativeUserFocusSeconds: 25 * 60,
        goals: const [
          GoalRewardInput(
            identity: 'default',
            targetSeconds: 25 * 60,
            focusedSeconds: 25 * 60,
          ),
        ],
        legacyLevel: box.get('garden_level', defaultValue: 1) as int,
        legacyExp: box.get('garden_exp', defaultValue: 0) as int,
      ),
    );
    final streak = extendStreak(
      (
        count: box.get('current_streak', defaultValue: 0) as int,
        lastDay: box.get('last_success_date') as String?,
      ),
      day: _today,
    );
    await box.putAll({
      'current_streak': streak.count,
      'last_success_date': streak.lastDay,
    });
  }

  Map<String, Object?> progressOf(Map<dynamic, dynamic> values) => {
        'gems': values['gems'],
        'level': values['level'],
        'exp': values['exp'],
        'streak': values['streak'],
        'lastSuccessDate': values['lastSuccessDate'],
      };

  Map<String, Object?> localProgress() => progressOf({
        'gems': settings().get('moldo_gems'),
        'level': settings().get('garden_level'),
        'exp': settings().get('garden_exp'),
        'streak': settings().get('current_streak'),
        'lastSuccessDate': settings().get('last_success_date'),
      });

  const merged = <String, Object?>{
    'gems': 1020,
    'level': 2,
    'exp': 125,
    'streak': 11,
    'lastSuccessDate': _today,
  };

  testWidgets('첫 동기화가 늦는 사이에 번 것은 서버 기록에 더한다', (tester) async {
    final server = FakeProfileServer(_serverProgress)
      ..readGate = Completer<void>();
    await launch(tester, server);

    await focus('before-profile');
    server.readGate!.complete();
    await tester.pump();
    await tester.pump();

    expect(localProgress(), merged);
    expect(progressOf(server.profile), merged);
  });

  testWidgets('첫 동기화에 실패하면 다음 실행에서 한 번만 더한다', (tester) async {
    final server = FakeProfileServer(_serverProgress)..readFails = true;
    await launch(tester, server);
    await focus('offline');
    expect(server.updates, isEmpty);

    server.readFails = false;
    await launch(tester, server);
    expect(localProgress(), merged);
    expect(progressOf(server.profile), merged);

    await launch(tester, server);
    expect(localProgress(), merged);
    expect(progressOf(server.profile), merged);
  });

  testWidgets('다시 설치해도 레벨과 EXP가 그대로이고 다음 세션이 더해진다', (tester) async {
    final server = FakeProfileServer(const {'level': 1, 'exp': 100});
    await launch(tester, server);
    expect(settings().get('garden_level'), 1);
    expect(settings().get('garden_exp'), 100);

    await focus('after-reinstall');

    expect(settings().get('garden_level'), 1);
    expect(settings().get('garden_exp'), 125);
  });

  testWidgets('새 계정은 번 것이 그대로 남는다', (tester) async {
    final server = FakeProfileServer();
    await launch(tester, server);
    await focus('first');
    await launch(tester, server);

    const earned = <String, Object?>{
      'gems': 20,
      'level': 1,
      'exp': 25,
      'streak': 1,
      'lastSuccessDate': _today,
    };
    expect(localProgress(), earned);
    expect(progressOf(server.profile), earned);
  });

  testWidgets('이미 서버를 읽었던 설치는 오프라인을 거쳐도 그대로이고 두 배가 되지 않는다', (tester) async {
    // 이전 버전이 서버를 읽으면 남기던 값들. 새 표시는 없다.
    await settings().putAll({
      'nickname': '서버 이름',
      'avatar_equipped_items_v1': <String, String>{},
      'moldo_gems': 1000,
      'garden_level': 2,
      'garden_exp': 100,
      'current_streak': 10,
      'last_success_date': '2026-12-24',
      'reward_ledger_v1': {'version': 1, 'totalExp': 460},
    });
    final server = FakeProfileServer(_serverProgress)..readFails = true;
    await launch(tester, server);
    await focus('offline');
    expect(localProgress(), merged);

    server.readFails = false;
    await launch(tester, server);

    expect(localProgress(), merged);
    expect(progressOf(server.profile), merged);
  });

  testWidgets('서버가 응답하지 않아도 앱 본문을 보여 준다', (tester) async {
    await tester.pumpWidget(
      home('user-a', sync: () => Completer<void>().future),
    );
    await tester.pump();
    expect(find.text('앱 본문'), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('앱 본문'), findsOneWidget);
  });

  testWidgets('계정을 바꾸면 새 사용자의 기록을 연다', (tester) async {
    await tester.pumpWidget(home('user-a'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(UserSession.studies.name, 'user-a');

    await tester.pumpWidget(home('user-b'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(UserSession.studies.name, 'user-b');
  });

  testWidgets('이전 기록이 있으면 고른 기록만 가져온 뒤 본문으로 간다', (tester) async {
    final importer = _FakeImporter();
    await tester.pumpWidget(home('user-a', importer: importer));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('가온'), findsOneWidget);
    expect(find.text('앱 본문'), findsNothing);

    await tester.tap(find.byKey(const Key('legacy-import-old')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(importer.imported, ('user-a', 'old'));
    expect(find.text('앱 본문'), findsOneWidget);
  });

  testWidgets('가져오지 않아도 본문으로 간다', (tester) async {
    final importer = _FakeImporter();
    await tester.pumpWidget(home('user-a', importer: importer));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('legacy-import-skip')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(importer.imported, isNull);
    expect(importer.skipped, 'user-a');
    expect(find.text('앱 본문'), findsOneWidget);
  });
}

class _FakeImporter extends LegacyAccountImporter {
  (String, String)? imported;
  String? skipped;

  @override
  Future<void> resume(String uid) async {}

  @override
  Future<List<LegacyAccount>> findCandidates(String uid) async => const [
        LegacyAccount(
          id: 'old',
          nickname: '가온',
          studyDays: 2,
          gems: 120,
          level: 2,
        ),
      ];

  @override
  Future<void> skip(String uid) async => skipped = uid;

  @override
  Future<void> importInto({
    required String uid,
    required String legacyId,
  }) async =>
      imported = (uid, legacyId);
}
