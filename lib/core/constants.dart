import 'package:moldo/core/app_environment.dart';

/// 지원 값은 AppEnvironment가 검증하는 prod, mock, test입니다.
/// 테스트 및 로컬 개발용. 프로덕션 빌드에서는 사용하지 않음.
const String env = String.fromEnvironment('ENV', defaultValue: 'prod');

/// 지원하지 않는 값은 암묵적으로 프로덕션이나 Mock으로 대체하지 않습니다.
final AppEnvironment appEnvironment = AppEnvironment.parse(env);

/// true면 서버에 연결하지 않고 Mock 서비스로 동작합니다.
final bool isMockMode = !appEnvironment.usesBackend;

/// Supabase 초기화 상태. main.dart에서 설정됨.
bool isBackendReady = false;

/// Firebase 초기화 상태. 분석(Analytics, Performance)과 푸시에만 사용함.
bool isFirebaseInitialized = false;
