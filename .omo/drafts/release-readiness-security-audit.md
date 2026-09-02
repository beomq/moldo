---
slug: release-readiness-security-audit
status: superseded
intent: clear
review_required: false
pending-action: use .omo/plans/moldo-release-readiness-audit.md
approach: P0 보안·서버 권위·릴리스 파이프라인을 먼저 차단 해소하고, P1 핵심 기능 정합성·데이터 마이그레이션·계정 삭제를 고친 뒤, 플랫폼 정책·관측성·접근성·스토어 제출을 검증하는 의존성 순서의 단일 계획
---

# Draft: release-readiness-security-audit

## Components (topology ledger)
<!-- Lock the SHAPE before depth. One row per top-level component that can succeed or fail independently. -->
<!-- id | outcome (one line) | status: active|deferred | evidence path -->
SEC | 인증과 비밀정보가 서버 검증·보안 저장소·nonce 기반으로 보호됨 | active | `lib/ui/auth/auth_gate.dart:165-210,293-320,345-430`; `android/app/src/main/res/values/strings.xml:3-5`
DATA | Firestore 규칙/서버 권위 함수가 그룹·보상·점수·프로필 변경을 검증하고 멱등성을 보장함 | active | `firebase.json:1`; `lib/data/service/social_service.dart:166-225,229-355,357-421,448-601`
CORE | 타이머, 일일 목표, 스트릭, 루틴, 보스 피해, 기록 집계가 포그라운드/백그라운드에서 동일함 | active | `lib/ui/timer/timer_view_model.dart:308-355,510-585,653-709,825-855,939-971`; `lib/ui/timer/timer_screen.dart:1150-1169`
RELEASE | 깨끗한 체크아웃에서 서명된 Android/iOS 산출물을 재현하고 단계적으로 배포·롤백할 수 있음 | active | `android/app/build.gradle:26-107`; `.github/workflows/build-staging.yaml:18-30`; `.github/workflows/deploy-prod.yaml:19-66`; `shorebird.yaml:1-8`
QUALITY | 중요 경계 테스트, 크래시/분석 관측, 접근성·현지화, 개인정보·스토어 정책이 출고 기준을 충족함 | active | `test/widget_test.dart:27-40`; `integration_test/timer_flow_test.dart:6-49`; `README.md:23-30`

## Open assumptions (announced defaults)
<!-- Record any default you adopt instead of asking, so the user can veto it at the gate. -->
<!-- assumption | adopted default | rationale | reversible? -->
출시 대상 | Android와 iOS를 모두 같은 Go/No-Go 기준에 포함 | 두 플랫폼의 배포 설정과 기능이 현재 함께 존재함 | yes
백엔드 권위 | 경제·그룹 관리·점수·보상은 Cloud Functions/서버 트랜잭션으로 이동하고 Firestore Rules는 직접 클라이언트 변경을 거부 | 클라이언트 검증은 변조 방지가 불가능함 | yes
소셜 로그인 | Kakao/Naver는 공급자 토큰을 서버에서 검증한 뒤 Firebase Custom Token 발급; 결정적 이메일/비밀번호 폐기 | 현재 방식은 공급자 인증을 우회함 | no for migrated auth identities, therefore migration/rollback todo required
테스트 전략 | 보안·정합성 결함은 failing-first TDD, CI/스토어 설정은 tests-after 정적 검사, 마지막에 에뮬레이터·실기기·스토어 샌드박스 수동 QA | 회귀 방지와 실제 출고 증거를 모두 필요로 함 | yes
현재 사용자 제한 | 이번 계획 단계에서는 빌드·테스트·앱 실행·시뮬레이션을 전혀 수행하지 않음 | 사용자가 우선 계획만 요청함 | yes

## Findings (cited - path:lines)
- **NO-GO / P0 인증:** Android 리소스에 Naver client secret이 평문 포함되어 있고(`android/app/src/main/res/values/strings.xml:3-5`), Kakao/Naver는 공급자 토큰 검증 없이 social UID에서 예측 가능한 Firebase 이메일/비밀번호를 생성한다(`lib/ui/auth/auth_gate.dart:165-200`). Apple credential은 nonce가 없다(`lib/ui/auth/auth_gate.dart:293-308`).
- **NO-GO / P0 데이터 권한:** 저장소에 `firestore.rules`/`storage.rules`가 없고 `firebase.json:1`에도 규칙 배포 설정이 없다. 클라이언트가 caller UID, damage, score, gems, exp, role을 직접 전달해 그룹/경제 상태를 변경한다(`lib/data/service/social_service.dart:166-225,229-355,357-421,448-601`).
- **NO-GO / P0 릴리스:** Gradle은 release 태스크에 7개 서명 환경변수와 keystore를 필수화한다(`android/app/build.gradle:26-58`), 하지만 staging/prod workflow는 이를 준비하지 않고 release build를 호출한다(`.github/workflows/build-staging.yaml:18-30`; `.github/workflows/deploy-prod.yaml:25-37`). Shorebird `app_id`도 비어 있다(`shorebird.yaml:1-8`).
- **NO-GO / P0 개인정보:** README는 개인정보를 전혀 수집하지 않는다고 명시한다(`README.md:23-30`). 실제 앱은 Firebase Auth/Firestore, Analytics, Performance, Sentry, 소셜 프로필 데이터를 사용하므로 스토어 공개와 정책이 사실과 불일치한다.
- **P1 핵심 기능:** 백그라운드 집중 완료는 일일 목표 달성을 검사하지 않고 항상 휴식으로 간다(`lib/ui/timer/timer_view_model.dart:833-847`). 완료 UI의 보스 피해/포인트는 이미 0으로 초기화된 `elapsedStudyTime`을 사용한다(`lib/ui/timer/timer_screen.dart:1150-1169`). 서버 스트릭 동기화는 로컬 스트릭 갱신보다 먼저 실행된다(`lib/ui/timer/timer_view_model.dart:563-573,680`).
- **P1 집계:** 오늘 누적을 분 단위로 잘라 초 목표를 판정하고(`lib/ui/timer/timer_view_model.dart:694-709`), 주간 루틴은 당일 누적이 아니라 현재 세션만 비교한다(`:653-668`). 같은 날짜 병합 시 갱신된 누적 시간을 다시 더해 가중 점수를 이중 계산한다(`:939-969`).
- **P1 소셜/보상:** 그룹 멤버 상태 쿼리는 10명 단위 chunk를 만들고 첫 chunk만 사용한다(`lib/data/service/social_service.dart:146-163`). 보스 ledger가 bossName만 키로 써 같은 이름의 다음 라운드 보상을 막고, attendance는 날짜/멤버 검증 없이 caller `isLate`를 신뢰하며 중복 호출 뒤 로컬 보상을 다시 준다(`:261-307,357-421`).
- **P1 계정 삭제:** 탈퇴는 Firebase Auth delete 예외를 삼키고(`lib/ui/settings/settings_view_model.dart:49-54`) Firestore/Hive/생체정보 삭제 및 재인증 처리가 없다.
- **QA/운영:** 위젯 테스트는 MyApp 존재만 확인하고(`test/widget_test.dart:27-40`), 유일한 E2E는 타이머 happy path뿐이다(`integration_test/timer_flow_test.dart:6-49`). 인증, Firestore Rules, 백그라운드/종료, 알림 권한, 마이그레이션, 접근성 경계가 없다.
- **dirty_worktree:** 현재 작업 트리에 대규모 수정/삭제/추적되지 않은 파일이 존재한다. 실행 계획은 사용자 변경을 덮어쓰거나 되돌리지 않고, 각 todo 시작 시 대상 경로 충돌을 확인해야 한다.
- 이번 조사는 파일 읽기와 정적 검색만 수행했다. 빌드, 테스트, 앱 실행, 에뮬레이터, 시뮬레이터, 실기기는 사용하지 않았다.

## Decisions (with rationale)
- 현재 배포 판정은 **NO-GO**다. P0 하나만으로도 차단이며, 현재 P0가 인증·데이터 권한·CI·개인정보 네 영역에 존재한다.
- 계획 우선순위는 Wave 0 비밀정보 폐기/원격 키 회전 및 배포 동결 → Wave 1 인증·Firestore 서버 권위 → Wave 2 핵심 타이머/경제 정합성 → Wave 3 CI·서명·플랫폼 정책 → Wave 4 개인정보/계정삭제/관측성/접근성 → Final Go/No-Go 증거다.
- 보안과 경제 로직은 pure Dart 엔진/thin ViewModel 원칙을 유지하되, 신뢰 경계 밖의 권위 검증은 서버로 이동한다.
- 실행자는 각 결함에 RED→GREEN 증거를 남기고, 최종 단계에서만 에뮬레이터·실기기·스토어 샌드박스를 사용한다. 현재 계획 단계에는 적용하지 않는다.

## Scope IN
- 인증(Apple/Google/Kakao/Naver/생체), 계정 삭제, 로컬 인증정보 저장/백업 정책
- Firestore Rules, 서버 권위 함수, 그룹·보상·점수·프로필·마이그레이션 멱등성
- 타이머 포그라운드/백그라운드, 일일 목표·스트릭·루틴·기록 집계·보스 피해
- Android/iOS 서명, Firebase 환경 분리, Shorebird, CI/CD, 권한/알림 정책, 버전/산출물 검증
- 테스트 경계, Sentry/GA4/FPM, 개인정보처리방침·스토어 선언, 접근성·현지화, 롤백

## Scope OUT (Must NOT have)
- 사용자 승인 전 제품 코드, 테스트, 빌드 설정 또는 `.omo/plans/` 파일 작성
- 이번 계획 단계에서 앱/테스트/빌드/에뮬레이터/시뮬레이터/실기기 실행
- `cmux-remote/` 등 moldo 앱과 무관한 untracked 하위 프로젝트 수정
- 요청과 무관한 UI 리디자인, 신규 게임/성장 기능, 대규모 아키텍처 재작성
- 사용자의 기존 dirty worktree 변경 되돌리기, 삭제, 포맷팅

## Open questions
- 없음. 위 기본값은 모두 현재 출시 안전성 목표에서 방어 가능한 선택이며, 승인 시 계획에 확정한다.

## Approval gate
status: superseded-by-existing-canonical-plan
<!-- When exploration is exhausted and unknowns are answered, set status: awaiting-approval. -->
<!-- That durable record is the loop guard: on a later turn read it and resume at the gate instead of re-running exploration. -->
approach: 위 5개 컴포넌트를 P0→P1→출고 검증 순서로 묶은 하나의 의사결정 완결형 계획을 `.omo/plans/release-readiness-security-audit.md`에 작성한다.
pending-action: none; user approved planning on 2026-07-18 and the canonical artifact is `.omo/plans/moldo-release-readiness-audit.md`. Approval does not authorize implementation.
