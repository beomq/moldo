# Moldo Architecture

## Overview

Pragmatic Layered Architecture를 채택합니다. Clean Architecture의 보일러플레이트를 피하면서도, 비즈니스 로직의 테스트 용이성과 UI의 재사용성을 확보합니다.

## Layer Structure

```
lib/
├── core/               # 앱 전역 상수, 유틸리티, 관측 서비스
│   ├── constants.dart
│   ├── analytics_service.dart
│   ├── sentry_service.dart
│   ├── theme/
│   └── utils/
├── timer/              # Feature-first: 비즈니스 로직 (pure Dart)
│   └── timer_engine.dart
├── data/               # 데이터 접근 계층
│   ├── model/
│   └── service/
├── di/                 # 의존성 주입
│   └── service_locator.dart
├── presentation/       # UI 계층 (향후 확장)
│   └── common/
└── ui/                 # 기존 화면 (점진적 이관 중)
    ├── timer/
    ├── garden/
    ├── social/
    ├── my_page/
    └── settings/
```

## Principles

1. **Business Logic in Pure Dart**: `lib/timer/timer_engine.dart`는 Flutter import 없이 테스트 가능합니다.
2. **DI Hybrid**: `get_it`은 싱글톤 서비스(`AnalyticsService`, `SocialService`)만 등록합니다. ViewModel은 `Provider`로 주입합니다.
3. **Observability by Default**: GA4, Sentry, Firebase Performance Monitoring은 기본 탑재입니다.
4. **Feature-First**: 비즈니스 로직은 탭/기능 단위로 모읍니다.

## Dependency Rules

- `core/`: 외부 프레임워크에 의존 가능 (Supabase, Firebase Analytics, Sentry 등)
- `timer/`: **Flutter/Firebase import 금지**. pure Dart만 사용.
- `data/`: Supabase, Hive 등 외부 SDK 직접 사용 가능. 서버 구조는 [SUPABASE.md](SUPABASE.md) 참고
- `ui/`: Flutter, Provider, feature 엔진 사용
