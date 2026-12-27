import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';

void main() {
  test('소셜 프로필이 없으면 테스트 사용자와 기린 사진을 노출하지 않는다', () {
    isBackendReady = false;
    final viewModel = MyPageViewModel();

    expect(viewModel.getNickname(), '몰두 사용자');
    expect(viewModel.getProfileImageUrl(), isNull);
  });

  test('서버 저장 실패 시 닉네임을 로컬이나 인증 프로필에 반영하지 않는다', () async {
    final tempDirectory =
        await Directory.systemTemp.createTemp('nickname_failure_test_');
    Hive.init(tempDirectory.path);
    final box = await Hive.openBox<dynamic>('settings_user-1');
    await box.put('nickname', '기존 이름');
    final viewModel = MyPageViewModel(
      userUid: () => 'user-1',
      socialServiceFactory: () => _FailingProfileService(),
    );

    try {
      await expectLater(
        viewModel.updateNickname('새 이름'),
        throwsStateError,
      );
      expect(box.get('nickname'), '기존 이름');
    } finally {
      await Hive.close();
      await tempDirectory.delete(recursive: true);
    }
  });

  test('서버 프로필을 읽기 전에 바꾼 닉네임은 기기에만 두었다가 함께 올린다', () async {
    final tempDirectory =
        await Directory.systemTemp.createTemp('nickname_unread_test_');
    Hive.init(tempDirectory.path);
    final box = await Hive.openBox<dynamic>('settings_user-1');
    await rememberServerProfileState(box);
    final viewModel = MyPageViewModel(
      userUid: () => 'user-1',
      socialServiceFactory: () => _FailingProfileService(),
    );

    try {
      await viewModel.updateNickname('새 이름');
      expect(box.get('nickname'), '새 이름');
    } finally {
      await Hive.close();
      await tempDirectory.delete(recursive: true);
    }
  });

  test('하루 기록을 지우면 그날의 정산 요약도 지우고 고른 것만 지운다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final directory = await Directory.systemTemp.createTemp('delete_summary_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    final records = await Hive.openBox<StudyData>('user-1');
    final settings = await Hive.openBox<dynamic>('settings_user-1');
    StudyData record(String date) => StudyData(
          date: date,
          totalStudyTime: '0:25:00.000000',
          targetedStudyTime: '1:00:00.000000',
          totalBreakTime: '0:00:00.000000',
          studyAndBreakTime: const [],
        );
    // 같은 날짜가 두 번 있는 것은 이전 계정에서 가져온 기록이다.
    final first = await records.add(record('2026-12-20'));
    final imported = await records.add(record('2026-12-20'));
    await records.add(record('2026-12-21'));
    await settings.putAll({
      'session_summary_v1_a': {'rewardDay': '2026-12-20'},
      'session_summary_v1_b': {'rewardDay': '2026-12-21'},
    });
    final viewModel = MyPageViewModel(userUid: () => 'user-1');
    Iterable<Object?> summaries() => settings.keys
        .where((key) => (key as String).startsWith('session_summary_v1_'));

    try {
      await viewModel.deleteItem(imported);
      expect(summaries(), ['session_summary_v1_a', 'session_summary_v1_b']);

      await viewModel.deleteItem(first);
      expect(summaries(), ['session_summary_v1_b']);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });

  test('같은 날 목표 없는 기록과 목표 있는 기록은 각자의 정산 요약만 지우고 되살린다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final directory = await Directory.systemTemp.createTemp('delete_goalless_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    final records = await Hive.openBox<StudyData>('user-1');
    final settings = await Hive.openBox<dynamic>('settings_user-1');
    StudyData record(String target) => StudyData(
          date: '2026-12-20',
          totalStudyTime: '0:25:00.000000',
          targetedStudyTime: target,
          totalBreakTime: '0:00:00.000000',
          studyAndBreakTime: const [],
        );
    final goal = await records.add(record('1:00:00.000000'));
    final goalless = await records.add(record('0:00:00.000000'));
    await settings.putAll({
      for (final (id, target) in [
        ('goal', '1:00:00.000000'),
        ('goalless', '0:00:00.000000'),
      ]) ...{
        'session_summary_v1_$id': {'rewardDay': '2026-12-20'},
        'study_projection_v1_$id': {
          'committed': true,
          'after': {'targetedStudyTime': target},
        },
      },
    });
    final viewModel = MyPageViewModel(userUid: () => 'user-1');
    Iterable<Object?> summaries() => settings.keys
        .where((key) => (key as String).startsWith('session_summary_v1_'));

    try {
      final deletedGoal = await viewModel.deleteItem(goal);
      expect(summaries(), ['session_summary_v1_goalless']);
      await viewModel.restoreItem(deletedGoal!);
      expect(summaries(), hasLength(2));

      await viewModel.deleteItem(goalless);
      expect(summaries(), ['session_summary_v1_goal']);
      await viewModel.deleteItem(goal);
      expect(summaries(), isEmpty);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });

  test('지운 기록을 되살리면 키와 모든 값, 정산 요약이 그대로고 같은 날짜의 다른 기록도 남는다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final directory = await Directory.systemTemp.createTemp('restore_study_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    var records = await Hive.openBox<StudyData>('user-1');
    var settings = await Hive.openBox<dynamic>('settings_user-1');
    StudyData record(String date, int minutes) => StudyData(
          date: date,
          totalStudyTime: Duration(minutes: minutes).toString(),
          targetedStudyTime: '1:00:00.000000',
          totalBreakTime: '0:05:00.000000',
          studyAndBreakTime: [
            Duration(minutes: minutes),
            const Duration(minutes: 5),
          ],
          focusScore: 4,
        );
    List<Object?> stored() => [
          for (final MapEntry(:key, :value) in records.toMap().entries)
            [
              key,
              value.date,
              value.totalStudyTime,
              value.targetedStudyTime,
              value.totalBreakTime,
              value.studyAndBreakTime,
              value.focusScore,
            ],
        ];
    final first = await records.add(record('2026-12-20', 25));
    await records.add(record('2026-12-20', 30));
    await records.add(record('2026-12-21', 35));
    await settings.putAll({
      'session_summary_v1_a': {'rewardDay': '2026-12-20', 'focusedSeconds': 1},
      'session_summary_v1_b': {'rewardDay': '2026-12-21', 'focusedSeconds': 2},
    });
    final recordsBefore = stored();
    final settingsBefore = settings.toMap();
    var uid = 'user-1';
    final viewModel = MyPageViewModel(userUid: () => uid);

    try {
      final deleted = await viewModel.deleteItem(first);
      expect(records.length, 2);
      expect(settings.keys, ['session_summary_v1_b']);
      // 되돌리기 전에 타이머가 같은 날짜의 기록을 새로 만들고 계정이 바뀐 경우.
      final added = await records.add(record('2026-12-20', 40));
      uid = 'user-2';

      await viewModel.restoreItem(deleted!);
      // 저장된 것을 다시 읽어 확인한다.
      await Hive.close();
      records = await Hive.openBox<StudyData>('user-1');
      settings = await Hive.openBox<dynamic>('settings_user-1');

      expect(records.get(added)?.totalStudyTime, '0:40:00.000000');
      await records.delete(added);
      expect(stored(), recordsBefore);
      expect(settings.toMap(), settingsBefore);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });

  test('기록별로 버리던 소수 초를 모아 온전한 분까지 센다', () {
    final model = MyPageViewModel();
    final total = model.stringToDuration('0:14:45.500000') +
        model.stringToDuration('00:15:14.500');

    expect(total, const Duration(minutes: 30));
  });

  test('집중도 평가가 없는 인터벌 기록도 리듬 분석에 포함한다', () {
    final viewModel = MyPageViewModel();
    final records = [
      StudyData(
        date: '2026-09-02',
        totalStudyTime: '0:30:00.000000',
        targetedStudyTime: '1:00:00.000000',
        totalBreakTime: '0:05:00.000000',
        studyAndBreakTime: const [],
      ),
      StudyData(
        date: '2026-09-03',
        totalStudyTime: '0:40:00.000000',
        targetedStudyTime: '1:00:00.000000',
        totalBreakTime: '0:10:00.000000',
        studyAndBreakTime: const [],
      ),
    ];

    final analysis = viewModel.getGoldilocksAnalysis(records);

    expect(analysis['hasEnoughData'], isTrue);
    expect(analysis['avgStudyMinutes'], 35);
    expect(analysis['avgBreakMinutes'], 8);
  });
}

final class _FailingProfileService implements SocialService {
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
  }) {
    throw StateError('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
