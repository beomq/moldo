<!-- Architecture Consensus (2026-05-30) -->
<moldo-architecture-principles>
**재사용성 우선 Pragmatic Layered Architecture**
비즈니스 로직은 pure Dart 엔진으로 분리하고 ViewModel은 thin binder만 담당. get_it은 싱글톤 서비스만 등록, ViewModel 주입은 Provider 사용. 공통 UI는 Atomic Design 기반 재사용 컴포넌트로 만들고 디자인 시스템 통합. 관측/테스트/배포는 기본 탑재(GA4·Sentry·FPM·Shorebird·Patrol). Pilot-first로 Timer Tab 1주 검증 후 확장. 모든 신규 위젯·로직·테마는 재사용 가능하게 설계하며 중복 코드 생성 금지.
</moldo-architecture-principles>