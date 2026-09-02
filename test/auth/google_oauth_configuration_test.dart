import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Google 로그인은 Firebase 웹 OAuth 클라이언트를 사용한다', () async {
    final googleServices = jsonDecode(
      await File('android/app/google-services.json').readAsString(),
    ) as Map<String, dynamic>;
    final clients = (googleServices['client'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final oauthClients = clients
        .expand((client) => (client['oauth_client'] as List<dynamic>)
            .cast<Map<String, dynamic>>())
        .toList();
    final configuredWebClientId = oauthClients
        .singleWhere((client) => client['client_type'] == 3)['client_id']
        as String;

    final authGate = await File('lib/ui/auth/auth_gate.dart').readAsString();
    expect(
      authGate,
      contains("defaultValue:\n        '$configuredWebClientId',"),
    );
  });
}
