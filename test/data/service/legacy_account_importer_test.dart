import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/legacy_account_importer.dart';
import 'package:moldo/data/service/profile_restore.dart';

const _firebaseUid = 'AbCdEfGhIjKlMnOpQrStUvWxYz12';
const _uid = '00000000-0000-4000-8000-00000000000a';
const _otherUid = '00000000-0000-4000-8000-00000000000b';

void main() {
  late Directory directory;
  late LegacyAccountImporter importer;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('legacy_import_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    Hive.registerAdapter(DurationAdapter(), override: true);
    importer = LegacyAccountImporter(directory: directory);

    final studies = await Hive.openBox<StudyData>(_firebaseUid);
    await studies.add(_study('2026-12-20'));
    await studies.add(_study('2026-12-21'));
    final settings = await Hive.openBox<dynamic>('settings_$_firebaseUid');
    await settings.putAll({
      'nickname': '가온',
      'moldo_gems': 120,
      'garden_exp': 400,
      'garden_level': 2,
      'attendance_outbox_v1_s1': {
        'groupIds': ['old']
      },
      'group_focus_seconds_2026-12-21': {'old': 60},
    });
    final routines =
        await Hive.openBox<dynamic>('weekly_routines_$_firebaseUid');
    await routines.put(1, {'title': '운동'});
    await Hive.close();
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('이전 기록을 찾아 새 계정으로 복사하고 원본은 남긴다', () async {
    final found = (await importer.findCandidates(_uid)).single;
    expect(
      (found.nickname, found.studyDays, found.gems, found.level),
      ('가온', 2, 120, 2),
    );

    await importer.importInto(uid: _uid, legacyId: found.id);

    final studies = await Hive.openBox<StudyData>(_uid);
    expect(studies.values.map((s) => s.date), ['2026-12-20', '2026-12-21']);
    expect(studies.values.first.studyAndBreakTime,
        [const Duration(minutes: 25), const Duration(minutes: 5)]);
    final settings = await Hive.openBox<dynamic>('settings_$_uid');
    expect(settings.get('nickname'), '가온');
    // 가져온 값도 서버 프로필을 읽은 뒤에 올린다.
    await rememberServerProfileState(settings);
    expect(isServerProfileUnread(settings), isTrue);
    expect((settings.get('profile_sync_outbox_v1') as Map)['gems'], 120);
    expect(settings.containsKey('attendance_outbox_v1_s1'), isFalse);
    expect(settings.containsKey('group_focus_seconds_2026-12-21'), isFalse);
    final routines = await Hive.openBox<dynamic>('weekly_routines_$_uid');
    expect(routines.get(1), {'title': '운동'});

    final original = await Hive.openBox<StudyData>(_firebaseUid);
    expect(original.length, 2);
  });

  test('옛 눈금의 경험치는 지금 눈금으로 바꿔 담는다', () async {
    final found = (await importer.findCandidates(_uid)).single;
    final legacy = await Hive.openBox<dynamic>('settings_${found.id}');
    await legacy.putAll({'garden_level': 2, 'garden_exp': 200});
    await legacy.close();

    await importer.importInto(uid: _uid, legacyId: found.id);

    final settings = await Hive.openBox<dynamic>('settings_$_uid');
    final imported = settings.get('legacy_import_v1') as Map;
    // 옛 2레벨 200/250은 누적 1032, 지금 눈금의 2레벨 672다.
    expect((imported['level'], imported['exp']), (2, 672));
  });

  test('한 계정이 가져간 기록은 다른 계정에 다시 보이지 않는다', () async {
    final found = (await importer.findCandidates(_uid)).single;
    await importer.importInto(uid: _uid, legacyId: found.id);
    expect(await importer.findCandidates(_uid), isEmpty);
    expect(await importer.findCandidates(_otherUid), isEmpty);
  });

  test('새로 시작을 고르면 다시 묻지 않지만 다른 계정은 고를 수 있다', () async {
    await importer.skip(_uid);
    expect(await importer.findCandidates(_uid), isEmpty);
    expect(await importer.findCandidates(_otherUid), hasLength(1));
  });

  test('복사 도중 종료돼도 중복 없이 이어서 끝낸다', () async {
    final id = _firebaseUid.toLowerCase();
    final settings = await Hive.openBox<dynamic>('settings_$_uid');
    await settings.put('legacy_import_pending_v1', id);
    final studies = await Hive.openBox<StudyData>(_uid);
    await studies.add(_study('2026-12-20'));

    await importer.resume(_uid);

    expect(studies.values.map((s) => s.date), ['2026-12-20', '2026-12-21']);
    expect(settings.containsKey('legacy_import_pending_v1'), isFalse);
  });
}

StudyData _study(String date) => StudyData(
      date: date,
      totalStudyTime: '00:25:00',
      targetedStudyTime: '02:00:00',
      totalBreakTime: '00:05:00',
      studyAndBreakTime: [
        const Duration(minutes: 25),
        const Duration(minutes: 5),
      ],
    );
