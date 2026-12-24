import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/legacy_account_importer.dart';
import 'package:moldo/ui/auth/signed_in_home.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('signed_in_home_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    Hive.registerAdapter(DurationAdapter(), override: true);
    // 위젯 테스트의 가짜 시계 안에서는 파일을 열 수 없어 미리 열어 둔다.
    await Hive.openBox<dynamic>('legacy_account_claims_v1');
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
