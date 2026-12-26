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
