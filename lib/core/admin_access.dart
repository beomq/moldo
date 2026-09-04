import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';

bool hasAdminAvatarAccess(Map<String, dynamic>? claims) =>
    claims?['admin'] == true;

abstract interface class AvatarAdminAccessProvider {
  Future<bool> hasAllAccess();
}

final class FirebaseAvatarAdminAccessProvider
    implements AvatarAdminAccessProvider {
  const FirebaseAvatarAdminAccessProvider();

  @override
  Future<bool> hasAllAccess() async {
    if (!isFirebaseInitialized) return false;
    final user = currentFirebaseUser;
    if (user == null) return false;
    final token = await user.getIdTokenResult(true);
    return hasAdminAvatarAccess(token.claims);
  }
}
