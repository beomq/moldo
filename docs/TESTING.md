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

## E2E Tests (Patrol)

### 로컬 실행
```bash
# Android
patrol test --target integration_test/timer_flow_test.dart

# iOS
patrol test --target integration_test/timer_flow_test.dart --device "iPhone 15"
```

### 주의사항
- Patrol은 실제 기기/에뮬레이터에서 실행됩니다.
- CI에서는 nightly로 실행됩니다 (PR 체크에는 포함되지 않음).

## 서버 스키마 테스트

Postgres 엔진(PGlite)에서 `supabase/migrations`를 그대로 실행해 권한과 RPC를 검증합니다.

```bash
cd supabase/tests && npm ci && npm test
```
