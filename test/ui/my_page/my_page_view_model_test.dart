import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';

void main() {
  test('소셜 프로필이 없으면 테스트 사용자와 기린 사진을 노출하지 않는다', () {
    isFirebaseInitialized = false;
    final viewModel = MyPageViewModel();

    expect(viewModel.getNickname(), '몰두 사용자');
    expect(viewModel.getProfileImageUrl(), isNull);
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
