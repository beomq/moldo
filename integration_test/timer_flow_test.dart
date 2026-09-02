import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:moldo/main.dart' as app;

void main() {
  patrolTest(
    '타이머 설정 → 시작 → 완료 → 보상 확인',
    ($) async {
      app.main();
      await $.pumpAndSettle();

      // 1. Timer 탭(하단 네비게이션) 진입
      await $('타이머').tap();
      await $.pumpAndSettle();

      // 2. 집중 시간 설정 확인: 설정 패널을 열었다가 닫기
      await $('설정').tap();
      await $.pumpAndSettle();
      await $('닫기').tap();
      await $.pumpAndSettle();

      // 3. "바로 시작" 버튼 탭 → 집중 시작
      await $('바로 시작').tap();
      await $.pumpAndSettle();

      // 4. 집중 중 상태 확인 ("일시정지" 버튼이 노출되어야 함)
      expect($('일시정지'), findsOneWidget);

      // 5. "세션 완료" 버튼 탭 → 집중도 평가 바텀시트 노출
      await $('세션 완료').tap();
      await $.pumpAndSettle();

      // 6. 집중도 평가 다이얼로그 제목 확인
      expect($('이번 학습 세션은 어떠셨나요? 🧐'), findsOneWidget);

      // 7. "기록 및 몰입 리포트 발행" 버튼 탭 → 보상 팝업 노출
      await $('기록 및 몰입 리포트 발행').tap();
      await $.pumpAndSettle();

      // 8. 보상 획득 UI 요소 확인
      expect($('몰두 세션 완료!'), findsOneWidget);

      // 9. "확인" 버튼 탭 → 팝업 닫기
      await $('확인').tap();
      await $.pumpAndSettle();

      // 10. 타이머가 idle 상태로 복귀했는지 확인 ("바로 시작" 버튼 재등장)
      expect($('바로 시작'), findsOneWidget);
    },
  );
}
