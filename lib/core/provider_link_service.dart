import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 탈퇴할 때 네이버, 애플과의 연결을 끊을 수 있도록 로그인 직후 서버에 자격을 맡긴다.
///
/// 비밀키가 필요한 일이라 서버 함수(link-provider)가 토큰을 보관하고, 탈퇴는
/// delete-account가 처리한다. 앱에는 토큰을 따로 저장하지 않는다.
class ProviderLinkService {
  ProviderLinkService({
    Future<void> Function(Map<String, String> body)? send,
    this.retryDelays = const [Duration(seconds: 2), Duration(seconds: 6)],
  }) : _send = send ?? _invoke;

  final Future<void> Function(Map<String, String> body) _send;
  final List<Duration> retryDelays;

  /// 실패해도 로그인은 유효하므로 예외를 던지지 않는다. 맡겼으면 true를 돌려준다.
  Future<bool> remember(String provider, String? credential) async {
    if (credential == null || credential.isEmpty) {
      debugPrint('[ProviderLink] $provider 자격을 받지 못했습니다.');
      return false;
    }
    for (var attempt = 0;; attempt++) {
      try {
        await _send({'provider': provider, 'credential': credential});
        return true;
      } on Object catch (error) {
        // 4xx는 다시 보내도 결과가 같다.
        final rejected = error is FunctionException && error.status < 500;
        if (rejected || attempt >= retryDelays.length) {
          debugPrint('[ProviderLink] $provider 연결 정보 저장 실패: $error');
          return false;
        }
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  static Future<void> _invoke(Map<String, String> body) =>
      Supabase.instance.client.functions
          .invoke('link-provider', body: body)
          .timeout(const Duration(seconds: 20));
}
