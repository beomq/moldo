import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/provider_link_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  ProviderLinkService service(
          Future<void> Function(Map<String, String>) send) =>
      ProviderLinkService(
        send: send,
        retryDelays: const [Duration.zero, Duration.zero],
      );

  test('제공자와 자격을 서버에 보낸다', () async {
    final sent = <Map<String, String>>[];
    final ok = await service((body) async => sent.add(body))
        .remember('naver', 'refresh');
    expect(ok, isTrue);
    expect(sent, [
      {'provider': 'naver', 'credential': 'refresh'},
    ]);
  });

  test('자격이 없으면 보내지 않는다', () async {
    var calls = 0;
    final links = service((_) async => calls++);
    expect(await links.remember('apple', null), isFalse);
    expect(await links.remember('apple', ''), isFalse);
    expect(calls, 0);
  });

  test('일시적인 실패는 다시 보내고 끝내 실패해도 예외를 던지지 않는다', () async {
    var calls = 0;
    final recovers = service((_) async {
      if (++calls < 3) throw const FunctionException(status: 503);
    });
    expect(await recovers.remember('naver', 'x'), isTrue);
    expect(calls, 3);

    calls = 0;
    final offline = service((_) async {
      calls++;
      throw StateError('offline');
    });
    expect(await offline.remember('naver', 'x'), isFalse);
    expect(calls, 3);
  });

  test('서버가 거부한 요청은 되풀이하지 않는다', () async {
    var calls = 0;
    final links = service((_) async {
      calls++;
      throw const FunctionException(status: 422);
    });
    expect(await links.remember('apple', 'x'), isFalse);
    expect(calls, 1);
  });
}
