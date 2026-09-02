import 'package:get_it/get_it.dart';

/// Global service locator for singleton services only.
/// ViewModels MUST be provided via Provider, not get_it.
final GetIt sl = GetIt.instance;

/// 환경별 의존성 등록
/// [env]는 'prod', 'dev', 'mock' 중 하나
void configureDependencies({required String env}) {
  // TODO: Register services based on env
  // Example:
  // if (env == 'mock') {
  //   sl.registerLazySingleton<SocialService>(() => MockSocialService());
  // } else {
  //   sl.registerLazySingleton<SocialService>(() => FirebaseSocialService());
  // }
}
