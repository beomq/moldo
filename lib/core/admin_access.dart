import 'package:moldo/core/current_user.dart';

bool hasAdminAvatarAccess(Map<String, dynamic>? claims) =>
    claims?['admin'] == true;

abstract interface class AvatarAdminAccessProvider {
  Future<bool> hasAllAccess();
}

/// app_metadata는 서버(service_role)만 바꿀 수 있어 권한 판단에 쓸 수 있다.
/// 사용자가 직접 바꿀 수 있는 user_metadata로 판단하면 안 된다.
final class SupabaseAvatarAdminAccessProvider
    implements AvatarAdminAccessProvider {
  const SupabaseAvatarAdminAccessProvider();

  @override
  Future<bool> hasAllAccess() async =>
      hasAdminAvatarAccess(currentAuthUser?.appMetadata);
}
