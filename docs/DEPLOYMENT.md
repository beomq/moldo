# Deployment Guide

## 자동으로 도는 것

| 워크플로 | 언제 | 하는 일 |
|---|---|---|
| ci.yaml | 모든 브랜치에 푸시할 때 | 포맷, 분석, 앱 테스트, Supabase 스키마 테스트 |
| e2e.yaml | main에 합쳐질 때 | Android 에뮬레이터에서 집중 한 번을 끝까지 진행 |
| release.yaml | v버전 태그에서 직접 실행할 때 | CI를 다시 통과한 뒤 고른 플랫폼을 TestFlight와 Play 내부 테스트에 업로드 |

docs/와 store-assets/만 바뀐 푸시에는 CI와 E2E가 돌지 않는다.

## 배포하기

1. pubspec.yaml의 version을 올려 main에 합친다. + 뒤의 빌드 번호는 스토어에 올린
   적 없는 값이어야 한다.
2. 같은 버전으로 태그를 만들어 푸시하고, 그 태그에서 release.yaml을 실행한다. 태그와
   pubspec.yaml이 다르거나 브랜치에서 실행하면 멈춘다.

   ```bash
   git tag v1.0.10+16
   git push origin v1.0.10+16
   gh workflow run release.yaml --ref v1.0.10+16 -f platform=all
   ```

3. TestFlight와 Play 내부 테스트에서 확인한 뒤 각 콘솔에서 직접 공개한다.

bq 스튜디오의 프로젝트 화면에서 배포하기를 누르면 1과 2를 한 번에 한다.

한쪽만 올릴 때는 같은 태그에서 플랫폼을 골라 실행한다.

Supabase 마이그레이션과 Edge Function은 자동으로 배포하지 않는다. SUPABASE.md의
순서대로 직접 배포한다.

## GitHub 비밀키

저장소의 Settings > Secrets and variables > Actions에 등록한다.

### iOS

| 이름 | 값 |
|---|---|
| ASC_KEY_ID | App Store Connect API 키의 ID |
| ASC_ISSUER_ID | App Store Connect > 사용자 및 액세스 > 통합의 Issuer ID |
| ASC_KEY_P8 | 내려받은 AuthKey_*.p8 파일의 내용 |

인증서와 프로비저닝 프로필은 보관하지 않는다. scripts/ci/build_ipa.sh가 이 키로
Apple의 클라우드 서명을 받으며, 키에 Admin 권한이 있어야 한다.

### Android

| 이름 | 값 |
|---|---|
| MOLDO_ANDROID_KEYSTORE_B64 | 업로드 키스토어 파일의 base64 |
| MOLDO_ANDROID_KEYSTORE_PASSWORD | 키스토어 비밀번호 |
| MOLDO_ANDROID_KEY_ALIAS | 키 별칭 |
| MOLDO_ANDROID_KEY_PASSWORD | 키 비밀번호 |
| MOLDO_ANDROID_CERT_SHA256 | 업로드 인증서의 SHA-256 지문 |
| PLAY_SERVICE_ACCOUNT_JSON | Play Console에 초대한 서비스 계정의 JSON 키 |

키스토어는 GitHub 실행 환경의 임시 폴더에만 풀고 끝나면 지운다. 만든 AAB의 서명
지문이 MOLDO_ANDROID_CERT_SHA256과 다르면 올리지 않는다.

### 선택

| 이름 | 값 |
|---|---|
| SENTRY_DSN | 없으면 오류 수집 없이 빌드한다 |

## 환경 변수

```bash
# 서버 없이 실행
flutter run --dart-define=ENV=mock

# Sentry 활성화
flutter run --dart-define=SENTRY_DSN=https://...
```

## Shorebird

아직 연결하지 않았다. 쓰려면 shorebird.dev에서 앱을 만들고 shorebird.yaml에 app_id를
넣은 뒤, release.yaml의 빌드를 shorebird release로 바꾼다. 스토어에 올린 빌드와
Shorebird에 등록한 빌드가 같아야 패치가 적용된다.
