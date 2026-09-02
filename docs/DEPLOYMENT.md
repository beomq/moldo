# Deployment Guide

## 버전 관리

Single source of truth: `pubspec.yaml`

```yaml
version: 1.0.4+5
```

Android/iOS는 Flutter build 변수를 통해 자동 동기화됩니다.

```bash
dart run scripts/sync_version.dart
```

## 브랜치 전략

- `main`: 프로덕션
- `develop`: 스테이징
- `feature/*`: 기능 개발

## 배포 플로우

### 1. 스테이징 배포 (develop 머지 시 자동)
- 프로덕션 서명과 `ENV=prod` 설정으로 APK 빌드
- Firebase App Distribution으로 APK 배포

### 2. 프로덕션 배포 (tag push 시 자동)

```bash
git tag v1.0.5+6
git push origin v1.0.5+6
```

GitHub Actions가 자동으로 실행:
1. 임시 디렉터리에 Android 업로드 키 materialize
2. `ENV=prod`, `SENTRY_DSN`으로 Android AAB 빌드
3. AAB 서명 인증서 SHA-256 검증
4. 검증된 Android AAB → Play Store (Internal Testing)
5. iOS → App Store Connect (TestFlight)
6. Shorebird release 생성

Android 키스토어는 저장소나 작업 디렉터리에 기록하지 않습니다. 워크플로는
GitHub runner의 `$RUNNER_TEMP` 아래에만 키스토어를 만들고 성공/실패와 관계없이
항상 삭제합니다. Gradle release task는 materialize된 경로와 비밀번호/alias 중
하나라도 없으면 aggregate task(`assemble`, `build` 포함)에서도 실패합니다.

## Shorebird OTA 패치

### 패치 생성
```bash
shorebird patch --platforms=android,ios
```

### 릴리스 생성
```bash
shorebird release android
shorebird release ios
```

## 환경 변수

빌드 시 `--dart-define` 사용:

```bash
# Mock 모드
flutter run --dart-define=ENV=mock

# Sentry 활성화
flutter run --dart-define=SENTRY_DSN=https://...
```

## Secrets (GitHub)

- `SENTRY_DSN`
- `FIREBASE_SERVICE_ACCOUNT`
- `FIREBASE_APP_ID_ANDROID`
- `SHOREBIRD_TOKEN`

Android release signing용 owner-held secret 6개:

- `MOLDO_ANDROID_KEYSTORE_B64`: 업로드 키스토어 파일의 base64
- `MOLDO_ANDROID_KEYSTORE_PASSWORD`
- `MOLDO_ANDROID_KEY_ALIAS`
- `MOLDO_ANDROID_KEY_PASSWORD`
- `MOLDO_ANDROID_CERT_SHA256`: 업로드 인증서 SHA-256 fingerprint
- `MOLDO_ANDROID_APPLICATION_ID`: `com.beomseok.moldo`

위 6개 값은 `deploy-prod.yaml`과 `build-staging.yaml`이 실행되는 GitHub
Environment 또는 repository secret에 등록해야 합니다. 값 자체나 materialize된
`MOLDO_ANDROID_KEYSTORE_PATH`를 커밋하지 않습니다. Play 업로드는 AAB의 실제 서명
fingerprint가 `MOLDO_ANDROID_CERT_SHA256`과 일치한 뒤에만 실행됩니다.
