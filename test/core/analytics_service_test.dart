import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/analytics_service.dart';
import 'package:moldo/core/constants.dart';

void main() {
  test('Firebase가 초기화되지 않아도 AnalyticsService를 생성할 수 있다', () {
    isFirebaseInitialized = false;

    expect(AnalyticsService.new, returnsNormally);
  });
}
