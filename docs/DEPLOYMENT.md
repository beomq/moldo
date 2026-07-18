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
- Firebase App Distribution으로 APK 배포

### 2. 프로덕션 배포 (tag push 시 자동)

```bash
git tag v1.0.5+6
git push origin v1.0.5+6
```

GitHub Actions가 자동으로 실행:
1. Android AAB → Play Store (Internal Testing)
2. iOS → App Store Connect (TestFlight)
3. Shorebird release 생성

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
