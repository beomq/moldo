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

      // 2. "바로 시작" 버튼 탭 → 집중 시작
      await $('바로 시작').tap();
      await $.pumpAndSettle();

      // 3. 집중 중 상태 확인
      expect($('일시정지'), findsOneWidget);

      // 4. 현재까지 기록을 저장하고 종료
      await $('중단').tap();
      await $.pumpAndSettle();
      await $('타이머 종료').tap();
      await $.pumpAndSettle();

      // 5. 집중도 입력 없이 단일 결과 화면에 보상 표시
      expect($('세션 완료'), findsOneWidget);
      expect($('EXP'), findsOneWidget);
      expect($('젬'), findsOneWidget);
      expect($('몰두 P'), findsOneWidget);

      // 6. 결과 확인 후 idle 복귀
      await $('확인').tap();
      await $.pumpAndSettle();
      expect($('바로 시작'), findsOneWidget);
    },
  );
}
