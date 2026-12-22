/// Supabase 연결 정보.
///
/// publishable 키는 앱에 포함해도 되는 공개 키다. 데이터 보호는
/// supabase/migrations의 RLS와 RPC 권한이 담당한다.
abstract final class SupabaseConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://rwvseqvnygeqzwxubtam.supabase.co',
  );
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_d9So9qfEL7flvB37TYCn6Q_3FMSU-sB',
  );

  /// 네이버 웹 로그인이 끝난 뒤 앱으로 돌아오는 주소.
  static const callbackScheme = 'moldo';
  static const callbackUrl = '$callbackScheme://login-callback';
}
