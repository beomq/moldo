# Supabase 백엔드

프로젝트: beomq-app (rwvseqvnygeqzwxubtam, 서울 리전)

## 구조

- 스키마와 권한: supabase/migrations/
- 서버 설정 중 코드로 관리하는 항목: supabase/config.jsonc
- 앱 연결 정보: lib/core/supabase_config.dart
- 앱 구현: lib/data/service/supabase_social_service.dart

앱은 테이블에 직접 쓰지 않는다. 모든 쓰기는 RPC 함수가 호출자를 auth.uid()로
확인한 뒤 처리한다. 앱이 직접 읽을 수 있는 테이블은 실시간 구독에 필요한
mates와 groups뿐이며, 같은 모임 멤버에게만 보인다.

젬 잔액은 기기가 기준이다. 출석 보상, 보스 격파 보상, 지각 벌금은 서버가
gem_grants에 기록하고, 앱이 한 번만 반영한 뒤 확인을 보낸다. 자신의 젬,
경험치, 레벨 값 자체는 앱이 올린 값을 믿으므로 조작을 막지는 못한다.

## 스키마 변경

1. supabase/migrations/에 새 파일을 추가한다. 이미 적용한 파일은 고치지 않는다.
2. 테스트한다.

   ~~~bash
   cd supabase/tests && npm ci && npm test
   ~~~

3. 적용될 파일을 확인하고 적용한다.

   ~~~bash
   npx supabase link --project-ref rwvseqvnygeqzwxubtam
   npx supabase db push --remote --dry-run
   npx supabase db push --remote
   ~~~

## 로그인 제공자

| 제공자 | 방식 | 상태 |
|---|---|---|
| 구글 | 앱이 받은 ID 토큰 검증 | config.jsonc로 설정 |
| 애플 | 앱이 받은 ID 토큰 검증 | config.jsonc로 설정 |
| 카카오 | 앱이 받은 ID 토큰 검증 | 대시보드에서 설정 필요 |
| 네이버 | 웹 로그인(custom:naver) | 대시보드에서 설정 필요 |

비밀키는 Supabase 대시보드에만 입력하고 저장소나 앱에 넣지 않는다.

### 카카오

1. 카카오 개발자 콘솔의 카카오 로그인 메뉴에서 OpenID Connect를 켠다. 켜지
   않으면 앱이 ID 토큰을 받지 못한다.
2. 같은 콘솔에서 Client Secret을 발급한다.
3. Supabase 대시보드의 Authentication > Sign In / Providers > Kakao를 켠다.
   - REST API Key: 네이티브 앱 키 c91eb2f10c46cbcc8db6a43086e81850
     (앱이 받은 ID 토큰의 aud 값이 네이티브 앱 키다.)
   - Client Secret Code: 2번에서 발급한 값
   - Allow users without an email: 켬

### 네이버

1. 네이버 개발자 센터에서 기존 Client Secret을 재발급한다. 이전 버전의 앱에는
   비밀키가 포함돼 있었다.
2. 로그인 오픈 API 서비스 환경에 웹을 추가하고 Callback URL을 등록한다.
   https://rwvseqvnygeqzwxubtam.supabase.co/auth/v1/callback
3. Supabase 대시보드에서 Custom Provider(OIDC)를 추가한다.
   - Identifier: custom:naver
   - Issuer: https://nid.naver.com
   - Client ID: GGT_TctusqSx12k3K_kM
   - Client Secret: 1번에서 재발급한 값
   - Scopes: openid profile
   - Allow users without an email: 켬

네이버의 OpenID Connect는 openid와 profile만 지원하고, ID 토큰에는 식별자만 담는다.
앱은 이메일을 쓰지 않으므로 네이버 콘솔의 제공 정보에서도 이메일을 뺀다. 이름도 넘어오지
않아 네이버 가입자의 첫 닉네임은 "몰두 사용자"이고, 마이페이지에서 바꿀 수 있다.

## 탈퇴와 로그인 연결 해제

앱에서 탈퇴하면 서버 함수 delete-account가 네이버, 애플과의 로그인 연결을 끊은 다음
계정을 지운다. 연결 해제에 쓰는 토큰은 로그인 직후 link-provider가 비공개 테이블
private.provider_tokens에 보관하고, 탈퇴하면 함께 지운다.

비밀키는 Supabase 대시보드의 Edge Functions > Secrets에 넣는다.

| 이름 | 값 |
|---|---|
| NAVER_CLIENT_SECRET | 네이버 개발자 센터의 Client Secret. custom:naver에 넣은 값과 같다 |
| APPLE_KEY_ID | 애플 개발자 사이트의 Keys에서 만든 Sign in with Apple 키의 Key ID |
| APPLE_PRIVATE_KEY | 같은 키의 .p8 파일 내용 전체. 파일은 한 번만 내려받을 수 있다 |

- 값이 없거나 틀리면 탈퇴는 끝나지만 연결은 남고, 함수 로그에 이유가 기록된다.
- 제공자 서버에 일시적인 장애가 있으면 계정을 지우지 않고 앱에 재시도를 안내한다.
- 애플 키를 넣기 전에 애플로 로그인한 계정은 토큰이 없어, 다시 로그인해야 연결을
  끊을 수 있다.
- 카카오와 구글의 연결은 끊지 않는다.

함수를 고치면 테스트한 뒤 배포한다.

~~~bash
(cd supabase/tests && npm test)
npx supabase functions deploy link-provider delete-account send-push --use-api --remote
~~~

## 푸시 알림

가입 신청은 방장에게, 승인은 신청한 사람에게 알린다.

1. request_join_group과 approve_member가 일을 적는 트랜잭션에서 private.push_notices에
   한 줄을 적는다. 한 사람의 신청은 한 시간에 모임마다 한 번, 같은 방장의 모임을 모두
   합쳐 세 번까지만 적는다.
2. 앱은 일이 끝난 뒤 send-push를 부르고 결과를 기다리지 않는다. 함수는 한 시간 안의
   아직 보내지 않은 줄을 모두 집으므로, 앞선 부름을 잃었어도 다음 부름에 함께 간다.
3. 신청이나 가입이 끝나면 아직 보내지 않은 그 알림도 지운다. 보내는 순간에는 아직
   방장인지를 다시 본다.

집은 줄은 다시 보내지 않는다. FCM에 장애가 나면 그 알림은 사라지고 함수 로그에
이유가 남는다. 신청과 승인은 모임방에서 그대로 볼 수 있다.

기기는 private.push_devices에 있다. FCM이 UNREGISTERED라고 답하면 지우고, 탈퇴하면 함께
지운다.

Firebase 콘솔의 프로젝트 설정 > 서비스 계정에서 만든 키의 JSON 전체를 Edge Functions >
Secrets에 FIREBASE_SERVICE_ACCOUNT_KEY로 넣는다. 값이 없으면 알림만 가지 않는다.

## 관리자 권한

아바타 전체 사용 권한은 app_metadata의 admin 값으로 판단한다. SQL Editor에서
지정하며, 해당 사용자가 다시 로그인하면 반영된다.

~~~sql
update auth.users
set raw_app_meta_data = raw_app_meta_data || '{"admin": true}'
where id = '사용자 UUID';
~~~

## 이전 버전의 로컬 기록

Firebase를 쓰던 버전은 공부 기록을 Firebase 사용자 ID로 기기에 저장했다. 새
버전에서 처음 로그인하면 이 기기의 이전 기록을 보여 주고 가져올지 묻는다. 원본은
지우지 않는다(lib/data/service/legacy_account_importer.dart).

## 무료 플랜에서 주의할 점

- 약 7일 동안 DB 사용이 거의 없으면 프로젝트가 정지된다.
- 실시간 동시 접속은 200개까지다. 모임방 안에서만 실시간 연결을 쓴다.
