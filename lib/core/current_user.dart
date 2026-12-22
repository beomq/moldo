import 'package:moldo/core/constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const defaultNickname = '몰두 사용자';

User? get currentAuthUser =>
    isBackendReady ? Supabase.instance.client.auth.currentUser : null;

String get currentUserUid => currentAuthUser?.id ?? 'local_test_user';

String get currentUserDisplayName =>
    displayNameFromMetadata(currentAuthUser?.userMetadata) ?? defaultNickname;

/// 소셜 제공자마다 다른 이름 필드에서 표시 이름을 고른다.
String? displayNameFromMetadata(Map<String, dynamic>? metadata) {
  for (final key in const ['nickname', 'full_name', 'name']) {
    final value = metadata?[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
