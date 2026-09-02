import 'package:flutter/foundation.dart';

/// Mock 환경에서만 사용하는 화면 접근 세션입니다.
///
/// Hive 테스트 데이터와 분리되어 있어 로그아웃해도 로컬 기록은 유지됩니다.
abstract final class MockAuthSession {
  static final ValueNotifier<bool> isSignedIn = ValueNotifier(true);

  static void signIn() => isSignedIn.value = true;

  static void signOut() => isSignedIn.value = false;

  @visibleForTesting
  static void reset() => isSignedIn.value = true;
}
