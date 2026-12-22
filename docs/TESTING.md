# Testing Guide

## Unit Tests

### 실행
```bash
# 전체 단위 테스트
flutter test

# 특정 파일
flutter test test/timer/timer_engine_test.dart

# 커버리지 포함
flutter test --coverage
```

### 커버리지 기준
- `lib/timer/` (도메인/비즈니스 로직): **≥ 20%**
- 전체: 점진적 확장

### 커버리지 체크
```bash
dart run scripts/check_coverage.dart lib/timer/ 20
```

## Widget Tests

```bash
flutter test test/widget_test.dart
```

## E2E Tests

에뮬레이터나 시뮬레이터를 켠 뒤 서버 없이 도는 Mock 모드로 실행합니다. 기록이 남는
최소 시간인 1분을 실제로 기다립니다.

```bash
flutter test integration_test/timer_flow_test.dart --dart-define=ENV=mock
```

main에 합쳐질 때마다 Android 에뮬레이터에서 실행됩니다.

## 서버 스키마 테스트

Postgres 엔진(PGlite)에서 `supabase/migrations`를 그대로 실행해 권한과 RPC를 검증합니다.

```bash
cd supabase/tests && npm ci && npm test
```
