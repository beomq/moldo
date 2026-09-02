# Moldo 제품·UX·기술 기획서

> 버전: 2.0  
> 작성일: 2026-07-10  
> 기준 소스: 현재 워킹트리, 앱 버전 `1.0.4+5`  
> 문서 상태: 제품 방향 확정안 + 구현 전 품질 게이트  
> 검토 범위: 정보구조, 전 화면 UX, 타이머 상태·백그라운드, Live Activity/Dynamic Island, Android 외부 타이머, 집중 잠금, 보상 경제, 소셜, 인증·보안, 접근성, 데이터 정합성, 테스트·운영

## 0. 문서 사용법

이 문서는 기존 v1.2를 현재 코드 기준으로 다시 작성한 제품 기준서다. 기존 문서의 “향후 구현”과 실제 구현 상태가 크게 달라졌으므로, 아래 상태 표기를 모든 기능에 적용한다.

| 상태 | 의미 |
|---|---|
| 구현 | 현재 코드와 실행 화면에서 확인됨 |
| 부분 구현 | UI 또는 일부 경로만 있고 신뢰성·정합성·네이티브 연결이 미완성 |
| 계획 | 아직 구현되지 않은 제품 요구사항 |
| 배포 차단 | 사용자 자산·기록·보안·핵심 동작을 훼손할 수 있어 신규 기능보다 먼저 수정해야 함 |

검증 당시 확인한 사실은 다음과 같다.

- iOS 시뮬레이터에서 현재 워킹트리 빌드 성공
- 단위·위젯 테스트 49개 통과
- `flutter analyze`는 175개 이슈로 실패
- Mock 모드 실행은 Firebase 미초기화 접근으로 런타임 실패
- `TimerWidget.swift` 소스는 있으나 Xcode Widget Extension 타깃이 없어 Dynamic Island에 표시되지 않음
- 테스트가 통과해도 0분 세션 보상처럼 잘못된 동작을 정상값으로 고정한 테스트가 존재함

따라서 “빌드 성공”이나 “테스트 통과”만으로 배포 가능 상태로 판단하지 않는다.

---

## 1. 제품 정의

### 1.1 한 줄 정의

Moldo는 사용자가 한 번의 선택으로 집중을 시작하고, 예측 가능한 집중과 가벼운 랜덤 휴식, 선택적 집중 잠금, 외부 타이머 표시, 성장 기록을 통해 다시 몰입하도록 돕는 집중 리듬 앱이다.

### 1.2 핵심 사용자 문제

1. 집중을 시작하기 전에 설정이 많아 시작 자체를 미룬다.
2. 다른 앱으로 빠져나간 뒤 집중 의도를 잃는다.
3. 앱이 백그라운드로 가면 남은 시간과 현재 단계가 불명확하다.
4. 실패 한 번이 스트릭 전체를 무너뜨리거나 과도한 벌금으로 이어지면 앱을 떠난다.
5. 보상과 소셜 기능이 실제 집중보다 더 큰 이득을 주면 타이머만 켜 두는 행동이 생긴다.

### 1.3 제품 원칙

- 시작은 1회 탭, 상세 설정은 선택 사항이어야 한다.
- 시간의 진실은 앱 프레임이 아니라 절대 시각과 영속 세션 상태가 결정한다.
- 사용자를 가두는 제품이 아니라 사용자가 미리 선택한 방해를 줄이는 제품이어야 한다.
- 안전 종료는 언제나 가능해야 하며 경제적·사회적 불이익을 주지 않는다.
- 보석으로 실패를 성공으로 바꾸거나 스트릭을 구매할 수 없다.
- 가장 큰 보상은 실제 집중 완료에서 나와야 한다.
- 경제·랭킹·벌금은 서버 권위 원장 없이는 출시하지 않는다.
- 의료·인지 향상·AI 같은 표현은 실제 근거와 기능 수준을 넘지 않는다.
- 게임·정원·소셜은 타이머의 재집중을 강화할 때만 유지한다.

### 1.4 비목표

- 해제 불가능한 기기 통제
- 부모 몰래 사용하는 자녀 통제 기능
- 기업용 MDM/Kiosk를 일반 사용자 기능처럼 제공
- 정신건강·ADHD 치료 또는 뇌파 안정 효과 주장
- 결제 또는 보석으로 성공 기록·스트릭·랭킹을 구매하는 구조

### 1.5 핵심 지표

| 구분 | 지표 | 목표 방향 |
|---|---|---|
| 활성화 | 설치 후 첫 유효 세션 시작까지 걸린 시간 | 감소 |
| 핵심 행동 | 시작한 세션의 계획 시간 완료율 | 증가 |
| 재사용 | 첫 완료 후 24시간 내 다음 세션 비율 | 증가 |
| 유지 | D1, D7, D30 유지율 | 증가 |
| 잠금 품질 | 잠금 세션 중 자발적 중단율 | 감소 |
| 회복 | 중단 후 같은 날 회복 세션 완료율 | 증가 |
| 안전 | 안전 종료, 권한 철회, 불공정 신고율 | 악화 시 즉시 중단 |
| 신뢰 | 보상 중복·누락·잔액 역행 건수 | 0 |

---

## 2. 현재 제품 구조

### 2.1 정보구조

현재 앱은 기존 문서의 5탭이 아니라 4탭이다.

| 탭 | 역할 | 현재 상태 | 제품 결정 |
|---|---|---|---|
| 타이머 | 집중 시작·진행·휴식·기록 | 부분 구현 | 앱의 홈이자 최우선 개선 대상 |
| 몰두스퀘어 | 모임 탐색·운영·보스·출석·게임 | 부분 구현 | 소셜 동기부여만 담당 |
| 정원 | EXP·레벨·퀘스트·젬·테마 | 부분 구현 | 완료 결과의 시각화로 축소·정교화 |
| 마이페이지 | 기록·주간 루틴·통계·설정 | 부분 구현 | 개요·기록·루틴의 명확한 구획 필요 |

게임은 독립 탭으로 되돌리지 않는다. 휴식 중 선택 활동 또는 모임 보스 진입점에서만 노출한다.

### 2.2 기능 현황

| 영역 | 확인된 구현 | 핵심 공백 |
|---|---|---|
| 타이머 | `TimerPhase` 7상태, `SessionConfig`, 최근 설정, 랜덤 휴식, 벽시계 보정 | 장시간 백그라운드 전이, 프로세스 종료 복원, 종료 결과 구분 |
| 외부 표시 | ActivityKit 호출, Android ongoing 알림, 전환 알람 소스 | iOS Widget Extension 타깃 부재, Android 16 Live Update 미적용 |
| 집중 잠금 | 없음 | 플랫폼별 기능 등급, 권한, 안전 종료, 정책 대응 전부 필요 |
| 정원·경제 | EXP·젬·레벨·퀘스트·테마를 Hive에 저장 | 서버 권위 원장과 멱등 정산 없음 |
| 모임 | 생성·가입·승인·강퇴·위임·출석·벌금·보스·방명록·스코어 | 날짜별 출석 원장, 서버 검증, 실제 랭킹, 에러 처리 부족 |
| 게임 | 잡념, 스트루프, 호흡, 카드 매치 4종 | 그룹 랭킹은 3종, 점수·보스 피해 클라이언트 권위 |
| 테라피 | 호흡 UI, 백색소음 선택 UI | 실제 오디오 재생 미구현, 과장된 효과 문구 |
| 분석 | 기록·차트·평균 기반 패턴 계산 | “AI 분석” 명칭 과장, 차트의 텍스트 대체 없음 |
| 운영 | GA4, Sentry, Firebase Performance 코드 | Mock 런타임 실패, 이벤트가 종료 원인을 충분히 구분하지 못함 |

### 2.3 현재 강점

- 4탭 구조가 타이머 중심으로 정리돼 있다.
- 순수 Dart 타이머·정원·게임 엔진과 ViewModel 구조의 기반이 있다.
- 라이트·다크 색상 토큰과 공통 UI 컴포넌트가 존재한다.
- 현재 타이머 화면의 레트로 픽셀 정체성은 일반적인 생산성 앱과 구분된다.
- 그룹 운영 기능의 범위가 넓고, 집중과 소셜 동기를 연결할 수 있는 재료가 충분하다.
- 랜덤 휴식은 Moldo만의 설명 가능한 차별점이 될 수 있다.

---

## 3. 현재 문제와 우선순위

### 3.1 P0 배포 차단

| 문제 | 사용자 영향 | 코드 근거 | 완료 조건 |
|---|---|---|---|
| 0분 보상 파밍 | 시작 직후 종료와 자기평가 5점으로 젬·EXP·스트릭·퀘스트·보스 피해를 반복 획득 | `timer_engine.dart:102-119`, `timer_screen.dart:868-921`, `timer_view_model.dart:510-573` | 유효 집중시간과 종료 결과를 서버가 검증하고 0분·테스트 프리셋은 보상 0 |
| 15초 테스트 프리셋 상시 노출 | 프로덕션 사용자가 보상 루프를 빠르게 반복 | `timer_screen.dart:2281-2334` | Debug/Profile 전용 컴파일 가드 또는 완전 제거 |
| 로컬 잔액이 서버를 덮어씀 | 재설치·다중 기기·보스 보상 뒤 잔액이 과거 값으로 역행 | `social_service.dart:591-654`, `timer_view_model.dart:527-573` | 서버 원장에 증감 명령만 전송하고 클라이언트 절대값 쓰기 제거 |
| 경제·그룹 권한의 클라이언트 신뢰 | 임의 보상·피해·출석·레벨 우회 가능 | `social_service.dart:230-420` | Cloud Functions 또는 신뢰 서버가 검증·정산하고 Rules가 직접 쓰기를 차단 |
| 인증 fail-open | Firebase 실패가 로그인 오류가 아니라 앱 본체·가짜 데이터 진입으로 이어짐 | `auth_gate.dart:29-32` | 재시도 가능한 오류 화면 또는 명시적 오프라인 게스트 모드로 분리 |
| Mock 모드 런타임 실패 | 테스트·개발 환경이 Firebase 미초기화 예외로 시작 불가 | `analytics_service.dart:10-15`, `focus_garden_widget.dart:47-49` | Mock 의존성 주입으로 Firebase singleton 접근 0, 앱 시작·주요 흐름 통과 |
| 소셜 로그인 보안 | Kakao/Naver 식별자로 예측 가능한 가상 비밀번호를 만들어 Firebase 로그인 | `auth_gate.dart:130-165` | 백엔드에서 공급자 토큰 검증 후 Firebase Custom Token 발급 |
| 앱 번들에 클라이언트 비밀 포함 | 역공학으로 외부 로그인 자격 증명 노출 가능 | `ios/Runner/Info.plist`의 `NidClientSecret` | 즉시 키 회전, 번들에서 제거, 백엔드 보관 |
| Dynamic Island 미동작 | 문서와 UI가 지원을 약속해도 실제 Xcode 빌드에는 표시 surface가 없음 | `ios/TimerWidget/*.swift`, `Runner.xcodeproj/project.pbxproj` | Widget Extension 타깃·제품·의존성·Embed 단계가 Runner에 포함 |
| 백그라운드 상태 전이 불완전 | 앱을 오래 떠나면 집중·휴식 전환과 기록이 포그라운드와 달라짐 | `timer_view_model.dart:750-921` | 임의 경과시간을 반복 전이 엔진으로 계산하고 1·2·10사이클 테스트 통과 |
| 프로세스 종료 복원 없음 | OS 회수·강제 종료 뒤 활성 세션과 알림이 분리 | `timer_view_model.dart:24-78` | 활성 세션 영속화, 재실행 복원 또는 명시적 기술 종료 정산 |

### 3.2 P1 핵심 사용성·신뢰

| 영역 | 문제 | 변경 방향 |
|---|---|---|
| 타이머 시작 | 일일 목표·상세 설정·주제/각오가 연속 노출될 수 있음 | 최근 리듬 카드의 `바로 시작`을 기본, 메타데이터는 선택 편집 |
| 목표 설정 | 타이머·마이페이지·레거시 시트에 중복 | 타이머 설정 시트 한 곳을 단일 편집 surface로 사용 |
| 휴식 | `autoStartBreak` 설명과 `breakReady` 수동 CTA가 충돌 | 자동/확인 후 시작을 사용자 설정대로 일관되게 적용 |
| 완료 순서 | 모임 네트워크 작업 전에 로컬 세션 저장이 완료되지 않음 | 로컬·서버 세션 저장 후 소셜 효과를 비동기 후처리 |
| 탭 상태 | 완료 뒤 정원·마이페이지가 새 보상과 기록을 즉시 반영하지 못할 수 있음 | 반응형 저장소 구독 또는 중앙 사용자 상태 제공 |
| 소셜 랭킹 | 실제 포인트가 아니라 임시 공식 사용 | 서버 정산된 실제 지표만 노출, 준비 전에는 랭킹 숨김 |
| 출석 | `checkedInMembers`가 날짜별 데이터가 아님 | `attendance/{yyyy-mm-dd}` 원장으로 분리 |
| 모임 작업 | join/leave/delete가 await·오류 상태·재시도 없이 성공처럼 보임 | 작업 중 비활성화, 성공 후 이동, 오류 유지·재시도 제공 |
| Garden | 유료 테마가 정원 표현을 바꾸지 않음 | 구매 전 미리보기, 구매 후 실제 표면 변경이 없으면 판매 중단 |
| 테라피 | 백색소음은 상태만 바뀌고 소리가 나지 않음 | 오디오 구현 전 기능 숨김, 근거 없는 뇌파·치료 문구 제거 |
| 분석 | 단순 평균을 AI로 표현 | `집중·휴식 패턴 분석`으로 변경하고 표본 수·한계 표시 |
| 계정 | 로그아웃·탈퇴 예외를 삼키고 화면을 닫음 | 재인증 요구 포함 오류 처리, 서버 데이터 삭제 범위 명시 |
| 버전 | 설정은 `1.0.0`, 실제 앱은 `1.0.4+5` | `package_info_plus`에서 동적 표시 |

### 3.3 P1 접근성

정적 검사 결과 `lib/ui` 아래에 `GestureDetector` 사용 20건, `Semantics` 사용 0건이 확인됐다. 현재 시뮬레이터의 레트로 타이머 화면도 Flutter 콘텐츠가 접근성 트리에 버튼으로 노출되지 않았다.

필수 수정 항목은 다음과 같다.

- 모든 동작을 `Button`, `InkWell` 등 의미가 있는 컨트롤로 제공하고 label·role·state를 노출
- iOS 44pt, Android 48dp 이상의 터치 영역 확보
- 아이콘 전용 닫기·뒤로·설정 버튼에 접근 가능한 이름 제공
- 타이머 변화와 토스트를 과도하게 매초 읽지 않되 중요한 단계 전환은 live announcement 제공
- 집중도 1~5 선택을 실제 라디오 그룹 또는 선택 버튼으로 구현
- 차트에 주간 합계·추이·핵심 인사이트의 텍스트 대체 제공
- 큰 글자 200%, VoiceOver, TalkBack, 색상 필터, 고대비에서 핵심 흐름 검증
- reduced motion에서 룰렛·호흡·게임 애니메이션 축소 또는 대체
- 정상 텍스트 대비 4.5:1, 큰 텍스트·아이콘 3:1 이상

### 3.4 P2 구조·품질

- `timer_screen.dart`, `social_feed_screen.dart`, `timer_view_model.dart`가 과대해 변경 영향과 테스트 비용이 높다.
- 테마 토큰과 공통 컴포넌트는 있으나 이를 설명하는 `DESIGN.md`가 없다.
- 레트로 픽셀 폰트가 본문·긴 설명에 적용되면 가독성이 급격히 떨어질 수 있다.
- 이모지가 구조적 아이콘과 핵심 카피에 혼재해 OS·언어별 외형이 달라진다.
- 한국어 하드코딩과 번역 리소스가 혼재한다.
- `flutter analyze` 175개 이슈 중 async gap 경고가 소셜 작업 신뢰 문제와 직접 연결된다.

---

## 4. 목표 정보구조와 UX

### 4.1 4탭 유지

| 탭 | 첫 화면의 한 가지 질문 | 주요 CTA |
|---|---|---|
| 타이머 | 지금 무엇에 얼마나 몰두할 것인가 | 바로 시작 |
| 몰두스퀘어 | 누구와 어떤 리듬으로 함께할 것인가 | 모임 참가/내 모임 열기 |
| 정원 | 내 집중이 무엇을 성장시켰는가 | 다음 성장 조건 보기 |
| 마이페이지 | 이번 주 리듬이 어떻게 변했는가 | 기록/루틴/설정 |

### 4.2 온보딩

온보딩은 첫 세션을 막지 않는 점진적 공개 방식으로 설계한다.

1. 첫 화면에서 기본 리듬 `25분 집중 · 5~9분 휴식`을 제안한다.
2. 사용자는 가입 직후 `바로 시작`으로 세션을 실행할 수 있다.
3. 첫 시작 직전에 외부 타이머를 켠 경우에만 알림/Live Activity 설명 후 권한을 요청한다.
4. 첫 완료 뒤 정원과 기록을 소개한다.
5. 세 번째 완료 뒤 몰두스퀘어를 제안한다.
6. 집중 잠금은 최소 3회의 일반 세션 완료 후 선택적으로 안내한다.
7. 보석 예치는 집중 잠금 경험 후 별도 동의로만 활성화한다.

### 4.3 디자인 방향

현재 레트로 픽셀 정체성은 유지하되 사용성을 위해 역할을 나눈다.

- `NeoDunggeunmoPro`: 숫자 타이머, 상태 라벨, 짧은 헤드라인, 배지에만 사용
- `SUIT`: 본문, 설정 설명, 오류, 접근성에 중요한 문장에 사용
- 테두리는 모든 컨테이너에 동일하게 쓰지 않고 선택·상태·집중 대상에만 사용
- 한 화면의 강조색은 현재 단계 기준 1개만 사용
- 비활성 CTA는 대비만 낮춘 버튼이 아니라 비활성 이유를 명확히 표시
- 이모지는 아이콘으로 사용하지 않고 일관된 벡터 아이콘 세트를 사용
- `DESIGN.md`에 색상·폰트·간격·모션·컴포넌트 상태·접근성 제약을 먼저 기록

---

## 5. 타이머 재설계

### 5.1 핵심 루프

```text
최근 리듬 또는 추천 리듬 확인
        ↓ 한 번 탭
집중 시작 ── 필요 시 일시정지/재개
        ↓ 집중 블록 종료
랜덤 휴식 확정
        ↓ 자동 시작 또는 확인 후 시작
휴식 ── 종료 시 다음 집중 자동 시작
        ↓ 오늘 목표 또는 사용자의 종료
세션 결과 정산·기록·정원 반영
```

### 5.2 시작 화면

기본 화면은 다음 정보만 우선 노출한다.

- 오늘의 추천 한 사이클
- 이번 집중 시간
- 휴식 범위
- 오늘 누적 목표 진행
- `바로 시작`
- 보조 동작 `주제 설정`, `세부 설정`

일일 목표는 시작을 막는 필수 입력이 아니다. 주제·각오가 비어 있어도 세션을 시작할 수 있다.

### 5.3 상태와 결과 분리

현재 7개 `TimerPhase`는 실행 단계로 유지하되, 세션 종료 결과를 별도 값으로 저장한다.

```text
TimerPhase
idle, focusing, pausedFocus, breakReady, breaking, pausedBreak, completed

SessionOutcome
completed, interrupted, safetyExit, technicalExit
```

`completed` phase와 `SessionOutcome.completed`는 같은 개념이 아니다. 단계는 UI 진행 상태이고 결과는 보상·스트릭·통계 정산 근거다.

### 5.4 상태별 CTA

| 상태 | Primary | Secondary | 위험 동작 |
|---|---|---|---|
| idle | 바로 시작 | 주제/설정 | 없음 |
| focusing | 일시정지 | 지금 휴식 | 중단 |
| pausedFocus | 계속 집중 | 휴식으로 전환 | 중단 |
| breakReady | 휴식 시작 | 휴식 건너뛰기 | 세션 종료 |
| breaking | 집중 재개 | 일시정지 | 세션 종료 |
| pausedBreak | 휴식 계속 | 집중 재개 | 세션 종료 |
| completed | 결과 보기 | 다시 시작 | 없음 |

중단은 Primary와 같은 위치·색으로 두지 않는다. `중단` 선택 뒤 결과와 보석 정산을 명확히 확인시키되, 안전 종료에는 지연·문장 입력·퀴즈·생체인증을 요구하지 않는다.

### 5.5 시간 엔진

모든 화면과 OS surface는 아래 단일 세션 상태를 읽는다.

```text
ActiveSession
  sessionId
  config
  phase
  outcome?
  startedAt
  phaseStartedAt
  phaseEndsAt
  pausedRemaining
  accumulatedFocusSeconds
  accumulatedBreakSeconds
  selectedBreakSeconds
  lockPolicy
  stakeTransactionId?
  externalSurfaceIds
  revision
  updatedAt
```

규칙은 다음과 같다.

- 카운트다운은 매 틱 감소값이 아니라 `phaseEndsAt - now`로 계산한다.
- 앱이 백그라운드에 있는 동안 여러 단계가 지났다면 반복 가능한 상태 전이 엔진으로 끝까지 계산한다.
- 시작·일시정지·재개·단계 전환·중단마다 로컬에 원자적으로 저장한다.
- 서버 정산이 필요한 세션은 `sessionId`와 `revision`을 멱등 키로 사용한다.
- 기기 시간 변경이 감지되면 서버 시각과 이벤트 순서로 정산하고 보상은 보류할 수 있다.

---

## 6. 백그라운드 타이머와 외부 표시

### 6.1 제품 요구사항

사용자는 앱을 떠난 뒤에도 다음을 한눈에 확인할 수 있어야 한다.

- 현재 단계: 집중, 휴식, 일시정지
- 남은 시간
- 주제
- 집중 잠금 활성 여부
- 다음 전환
- 앱으로 돌아가기

민감한 주제나 모임 이름은 잠금 화면 개인정보 설정에서 숨길 수 있어야 한다.

### 6.2 플랫폼별 구현 결정

| 플랫폼 | 권장 surface | 구현 원칙 | 보장할 수 없는 것 |
|---|---|---|---|
| iOS 26+ | AlarmKit countdown + Widget Extension | OS가 타이머·알람·pause/resume 상태를 관리 | 권한 거부 시 외부 표시·알람 |
| iOS 16.1~25 | ActivityKit Live Activity + 로컬 완료 알림 | 종료 시각을 전달해 시스템이 카운트다운 렌더링 | 0초 시점 자동 종료의 완전한 보장 |
| Dynamic Island 미지원 iPhone/iPad | Lock Screen Live Activity | 같은 ActivityConfiguration의 잠금 화면 표현 | Dynamic Island 표시 |
| Android 16/API 36+ | promoted Live Update ongoing notification | 시스템 chronometer 사용, 전환 시에만 갱신 | OEM·사용자 설정에 따른 chip 승격 |
| Android 15 이하 | 일반 ongoing notification | 같은 chronometer 알림으로 fallback | 상단 live chip |

초마다 Flutter에서 알림이나 Live Activity를 갱신하지 않는다. 시작·일시정지·재개·단계 전환·종료 때만 종료 시각과 상태를 갱신한다.

### 6.3 iOS 구현 요구

현재 `ios/TimerWidget` 소스는 Xcode 프로젝트에 연결되지 않았다. 다음 항목이 모두 필요하다.

- Widget Extension 타깃 생성
- Runner의 Target Dependency와 Embed App Extensions에 추가
- App/Extension 양쪽이 공유하는 `ActivityAttributes` 모듈
- `NSSupportsLiveActivities`
- `ActivityAuthorizationInfo().areActivitiesEnabled` 확인
- iOS 26+ `NSAlarmKitUsageDescription`과 AlarmKit 권한 흐름
- 앱 재실행 시 진행 중 Activity/Alarm과 `ActiveSession` 재결합
- 종료·취소·로그아웃 시 orphan Activity 정리

### 6.4 Android 구현 요구

- Android 13+ `POST_NOTIFICATIONS`를 기능 설명 뒤 요청
- Android 16+ `POST_PROMOTED_NOTIFICATIONS` 선언과 promotion 요청
- promotion 불가 시 일반 ongoing notification 유지
- `setWhen`, `setUsesChronometer(true)`, countdown 설정으로 시스템 카운트다운 사용
- 알림 탭 시 해당 `sessionId`로 복귀
- exact alarm은 핵심 타이머 정책에 맞는 하나의 권한 전략만 사용
- full-screen intent는 일반 타이머 전환에 기본 사용하지 않고 실제 알람 요구와 스토어 정책을 별도 검토

### 6.5 권한 UX

- 앱 시작 시 권한을 연속 요청하지 않는다.
- 사용자가 `잠금 화면에서 보기`를 켤 때 알림/Live Activity 권한을 설명한다.
- 사용자가 `집중 잠금`을 켤 때만 Screen Time/Usage Access 관련 권한을 설명한다.
- 권한이 거부돼도 인앱 타이머는 완전히 동작한다.
- 설정 화면은 `외부 타이머`, `전환 알림`, `집중 잠금`을 각각 분리해 상태와 fallback을 보여준다.

---

## 7. 집중 잠금

### 7.1 명칭과 약속

기능명은 `몰두 잠금`으로 한다. “다른 앱을 절대 열 수 없음”, “해제 불가”, “완전 잠금”은 사용하지 않는다.

권장 문구:

- iOS: “집중 중 선택한 앱과 웹사이트를 Apple Screen Time 기능으로 일시 제한합니다. 기기 소유자는 권한을 해제할 수 있습니다.”
- Android: “화면 고정과 집중 이탈 감지로 다른 앱 사용을 어렵게 합니다. 일반 Android 기기에서는 완전한 앱 차단을 보장하지 않습니다.”

### 7.2 플랫폼 현실

| 플랫폼 | 소비자 앱에서 가능한 범위 | 제품 결정 |
|---|---|---|
| iOS 16+ | FamilyControls로 사용자가 고른 앱·카테고리·웹사이트에 Shield 적용 | `선택 앱 제한` 제공, Apple Distribution entitlement 승인 필요 |
| Android 일반 기기 | Screen pinning은 사용자가 해제 가능, UsageStats는 이탈 감지만 가능 | `집중 가드`로 제공, 강제 차단 표현 금지 |
| Android 관리 기기 | Device Owner/DPC의 Lock task로 Kiosk 가능 | 학교·기업용 별도 제품에서만 검토 |

AccessibilityService, VPN, 오버레이로 일반 사용자 기기를 해제 불가능하게 만드는 경로는 채택하지 않는다. 정책 위험이 크고 앱 실행 자체를 정당하게 차단하는 범용 API도 아니다.

### 7.3 잠금 모드

| 모드 | 동작 | 보석 | 기본 대상 |
|---|---|---:|---|
| 소프트 | 방해 알림을 줄이고 외부 타이머 표시 | 0 | 모든 사용자 |
| 선택 앱 제한 | iOS Shield 또는 Android 화면 고정·이탈 감지 | 0 | 잠금 권한 동의 사용자 |
| 몰두 약속 | 선택 앱 제한 + 선택적 보석 예치 | 추천 예치액 | 일반 세션 3회 이상 완료 사용자 |

보석 잔액이 0이어도 잠금 기능을 사용할 수 있다. 보석은 기능 사용료가 아니라 사용자가 선택한 약속 장치다.

### 7.4 허용 앱과 안전 예외

다음 범주는 기본 허용 또는 실패 판정 제외 대상이다.

- 전화·긴급 연락·Emergency SOS
- 의료·건강·접근성 기능
- 인증 앱·비밀번호 관리자
- 지도·교통·승차권
- 카메라·문서처럼 사용자가 세션 전에 허용한 작업 도구
- 시스템 알람과 보호자·직장 연락 등 사용자가 지정한 필수 앱

앱 이름·패키지명 목록은 분석 서버로 보내지 않는다. 가능한 경우 플랫폼 토큰을 로컬에만 보관한다.

### 7.5 종료 결과

| 결과 | 보석 | 기록 | 완료 보상·퀘스트 | 스트릭·보스·랭킹 | 공개 여부 |
|---|---:|---|---|---|---|
| `completed` | 예치금 전액 반환 | 정상 기록 | 지급 | 성공 자격 | 사용자가 선택한 완료만 공유 |
| `interrupted` 자발적 중단 | 예치금 소각 | 실제 집중시간과 중단 표시 | 미지급 | 반영 안 함 | 기본 비공개 |
| `safetyExit` 안전 종료 | 전액 반환 | 중립 기록 또는 사용자 선택 삭제 | 미지급 | 중립 | 공개 금지 |
| `technicalExit` 앱·OS·권한 오류 | 전액 반환 또는 보류 후 환불 | 기술 종료로 기록 | 미지급 | 중립 | 공개 금지 |
| 시작 30초 이내 취소 | 전액 반환 | 기록 없음 | 미지급 | 중립 | 공개 금지 |

보석을 추가로 지불해 `interrupted`를 `completed`로 바꾸는 기능은 만들지 않는다.

### 7.6 예치금 규칙

```text
기본완료젬 = floor(계획집중분 / 10) × 2
권장예치 = min(사용가능 무료젬, 10, floor(기본완료젬 / 2))
```

예시:

| 계획 집중 | 기본 완료 젬 | 권장 예치 |
|---:|---:|---:|
| 25분 | 4 | 2 |
| 50분 | 10 | 5 |
| 90분 | 18 | 9 |

추가 규칙:

- 하루 최대 소각은 10젬
- 음수 잔액과 보석 빚 금지
- 향후 결제 젬이 생겨도 예치에 사용 금지
- 소각 젬은 방장·친구·운영자에게 이전하지 않고 경제에서 제거
- 미성년자로 알려진 계정은 예치 0만 허용
- 같은 사건에 개인 예치금과 모임 지각 벌금을 이중 부과하지 않음
- 방장이 타인의 잠금·예치금을 강제할 수 없음

### 7.7 중단 후 회복

중단 한 번으로 당일 스트릭을 즉시 파괴하지 않는다.

- 스트릭은 하루 최소 유효 집중 목표 달성으로 판정한다.
- 중단 뒤 남은 목표를 채우는 `회복 세션`을 제안한다.
- “17분의 집중은 기록됐어요. 오늘 8분을 더 채우면 스트릭을 이어갈 수 있어요.”처럼 이미 한 노력을 보여준다.
- 보석으로 스트릭 보존권을 구매하지 않는다.
- 반복 중단 시 벌금을 높이지 않고 세션 단축·허용 앱 조정·소프트 모드를 제안한다.

---

## 8. 보상 경제 재설계

### 8.1 선행 조건

보석 예치·벌금·랭킹은 서버 권위 원장과 종료 결과 검증이 완료되기 전에는 출시하지 않는다.

### 8.2 초기 밸런스

| 항목 | v2.0 제안 | 이유 |
|---|---:|---|
| 집중 EXP | 유효 집중 1분당 2 EXP | 실제 행동에 선형 연결 |
| 집중 젬 | `floor(유효 집중분 / 10) × 2` | 긴 세션만 과대 보상하지 않음 |
| focusScore 보너스 | 0 | 자기평가 파밍 방지, 회고 데이터로만 사용 |
| 일일 퀘스트 | 5 / 5 / 10젬 | 하루 최대 20젬으로 축소 |
| 일일 목표 | 10젬, 1일 1회 | 핵심 목표 보조 |
| 출석 | 정시 +2젬 | 그룹 생성·출석 파밍 방지 필요 |
| 지각 벌금 | 0 / 5 / 10젬 | 20젬 옵션 제거, 잔액 0 회피는 서버 정책으로 처리 |
| 보스 | 주간 개인 수령 상한 20젬 | 현재 100~200젬의 경제 지배 방지 |

수치는 서버 원장 안정화 후 원격 설정과 실험으로 조정한다. 단, 자기평가 점수와 경제는 다시 연결하지 않는다.

### 8.3 서버 원장

```text
users/{uid}
  profile
  progression

wallets/{uid}
  balance
  freeBalance
  revision

wallets/{uid}/ledger/{transactionId}
  type
  delta
  sourceId
  status
  createdAt

sessions/{sessionId}
  ownerUid
  config
  segments
  outcome
  validatedFocusSeconds
  settlementStatus

commitments/{commitmentId}
  sessionId
  stake
  result
  settlementTransactionId

groups/{groupId}/attendance/{yyyy-mm-dd}
groups/{groupId}/bossInstances/{bossInstanceId}
groups/{groupId}/rewardLedger/{transactionId}
```

### 8.4 서버 명령

- `startFocusSession`
- `appendSessionEvent`
- `finishFocusSession`
- `settleFocusCommitment`
- `claimDailyQuest`
- `checkInGroup`
- `attackBoss`
- `claimBossReward`

모든 명령은 사용자·멤버십·날짜·세션 상태·상한을 서버에서 검증하고 멱등 키를 요구한다. 클라이언트는 젬·EXP·레벨의 최종 절대값을 쓸 수 없다.

---

## 9. 소셜·정원·기록 기능 정리

### 9.1 몰두스퀘어

- `모임 둘러보기`와 `내 모임`의 필터 상태를 분리한다.
- 모임 내부는 `현재`, `기록`, `관리` 3구역으로 줄인다.
- 실제 서버 지표가 준비되기 전에는 임시 몰두 포인트 랭킹을 숨긴다.
- 가입·탈퇴·삭제·출석은 진행 중 상태와 재시도를 제공한다.
- 출석·사전 불참은 날짜별 원장으로 저장한다.
- 벌금·중단 이유·보유 잔액은 공개 피드에 쓰지 않는다.
- 보스 피해와 게임 점수는 서버가 입력 범위와 세션 근거를 검증한다.

### 9.2 정원

- 정원은 레벨 숫자보다 “다음 집중으로 무엇이 변하는지”를 먼저 보여준다.
- 테마는 구매 전에 실제 정원 미리보기를 제공한다.
- 테마가 시각 결과를 바꾸지 못하면 상점에서 제거한다.
- 퀘스트 수령과 잔액 변화는 서버 이벤트를 구독해 즉시 반영한다.
- `garden level`과 로드맵 level은 하나의 progression 모델로 통합한다.

### 9.3 마이페이지

한 개의 긴 피드를 다음처럼 나눈다.

1. 개요: 이번 주 집중, 완료율, 회복률, 스트릭
2. 기록: 날짜·주제·결과별 세션 목록
3. 루틴: 요일별 목표와 추천 리듬

추가 규칙:

- 기록 삭제는 확인 또는 Undo를 제공한다.
- 차트와 같은 정보를 텍스트로도 제공한다.
- `AI 분석`을 `집중·휴식 패턴 분석`으로 변경한다.
- 표본 2회 미만에는 결론 대신 데이터가 더 필요한 이유를 보여준다.
- 일일 목표 편집은 타이머 설정으로 연결하고 별도 중복 폼을 만들지 않는다.

### 9.4 게임과 테라피

- 게임 4종의 노출 위치와 그룹 랭킹 종목을 일치시킨다.
- 휴식 시간 또는 보스 레이드에서만 게임을 추천한다.
- 백색소음은 실제 재생·중단·볼륨·백그라운드 정책을 구현하기 전까지 숨긴다.
- “뇌파 안정”, “집중력 치료” 같은 표현은 삭제한다.
- reduced motion과 소리 끄기 상태를 지원한다.

---

## 10. 인증·개인정보·안전

### 10.1 인증

- Google/Apple은 공급자 credential을 Firebase Auth와 정상 연결한다.
- Kakao/Naver는 클라이언트에서 가상 이메일·비밀번호를 만들지 않는다.
- 백엔드가 공급자 access token을 검증하고 Firebase Custom Token을 발급한다.
- Firebase 초기화 실패는 인증 우회가 아니라 재시도 가능한 오류로 처리한다.
- 오프라인 게스트 모드를 제공한다면 보상·소셜·랭킹과 완전히 분리하고 명시적으로 표시한다.

### 10.2 비밀 관리

- 현재 앱 번들에 포함된 Naver client secret을 즉시 회전한다.
- 비밀은 앱 코드·Info.plist·번역·로그에 포함하지 않는다.
- 앱에 포함될 수밖에 없는 식별 키는 서버 비밀과 구분해 문서화한다.

### 10.3 계정 삭제

- 최근 로그인 필요 오류를 사용자에게 설명하고 재인증으로 연결한다.
- Auth 계정뿐 아니라 Firestore 프로필·세션·소셜 데이터·로컬 캐시의 삭제 범위를 명시한다.
- 삭제가 끝나기 전에 화면을 닫거나 성공 메시지를 표시하지 않는다.
- 법적 보존이 필요한 원장 데이터가 있다면 익명화·보존 기간을 개인정보 처리방침에 명시한다.

### 10.4 잠금 개인정보

- 선택한 앱·웹사이트 목록은 기본적으로 기기 밖으로 전송하지 않는다.
- Analytics에는 앱 이름·패키지·자유 입력 종료 이유를 보내지 않는다.
- 잠금 화면 주제 표시를 끌 수 있다.
- 안전 종료와 기술 종료는 소셜에 공개하지 않는다.

---

## 11. 관측과 실험

### 11.1 이벤트

| 이벤트 | 핵심 파라미터 |
|---|---|
| `focus_session_started` | 계획시간 구간, break 범위, 시작 surface |
| `focus_phase_changed` | 이전/다음 phase, foreground/background |
| `focus_session_ended` | outcome, 경과 비율, 복원 여부 |
| `external_timer_status` | platform, surface, permission, fallback |
| `focus_lock_started` | mode, 앱 개수 구간, 예치 구간 |
| `focus_lock_exit` | completed/interrupted/safety/technical |
| `focus_bond_settled` | returned/burned/refunded/pending, 금액 구간 |
| `focus_lock_permission_revoked` | platform, 세션 중 여부 |
| `recovery_session_completed` | 중단 후 경과시간 구간 |
| `wallet_reconciliation_error` | 원장 revision, 오류 유형 |

### 11.2 실험 순서

1. 이벤트 A/A 테스트로 중복·누락·세션 식별 오류를 확인한다.
2. 일반 세션과 `선택 앱 제한 + 예치 0`을 비교한다.
3. 동의한 사용자 안에서 예치 0과 권장 예치를 비교한다.
4. 중단 직후 종료와 회복 세션 제안을 비교한다.
5. iOS·Android, 신규·기존, 저잔액 사용자를 분리 분석한다.

안전 종료 제공 여부, 공개 망신, 미성년자 벌금은 실험 변수가 아니라 고정 금지 조건이다.

---

## 12. 구현 로드맵

### Phase 0. 출시 중단선 복구

- 0분 보상·테스트 프리셋 파밍 차단
- 서버 권위 wallet/session ledger 구축
- Firestore 직접 경제 쓰기 차단
- Kakao/Naver Custom Token 인증 전환
- 노출된 비밀 회전·제거
- Firebase fail-open 제거
- Mock 의존성 주입과 런타임 복구
- 계정 삭제·로그아웃 오류 처리

완료 기준: 0분·중복 호출·다중 기기·재설치·오프라인 재시도에서 잔액이 증가·감소·역행하지 않는다.

### Phase 1. 타이머 신뢰성

- `ActiveSession` 영속 모델
- 반복 가능한 시간 전이 엔진
- 프로세스 종료·재부팅 복원
- 로컬 저장 우선, 소셜 후처리
- iOS Widget Extension 연결
- iOS 26+ AlarmKit adapter
- iOS 16.1~25 ActivityKit fallback
- Android 16 Live Update + 이전 버전 ongoing fallback

완료 기준: 포그라운드, 5분·30분·2시간 백그라운드, 강제 종료 후 복원 결과가 같은 phase·기록·잔여시간을 만든다.

### Phase 2. Timer Tab UX·접근성 Pilot

- 원탭 시작
- 목표·주제·리듬 설정 단일화
- 상태별 CTA 정리
- `DESIGN.md` 작성과 공통 primitive 상태 정의
- Semantics·큰 글자·대비·reduced motion 적용
- 작은 iPhone, 큰 iPhone, iPad, Android 폴더블 검증

완료 기준: 신규 사용자가 설명 없이 기본 세션을 한 번의 CTA로 시작하고, VoiceOver/TalkBack으로 시작·일시정지·중단·완료할 수 있다.

### Phase 3. 몰두 잠금 PoC

- iOS FamilyControls Distribution entitlement 신청
- iOS 선택 앱·웹사이트 Shield PoC
- Android screen pinning·이탈 감지 PoC
- 필수 앱 허용 목록과 안전 종료
- 권한 철회·앱 삭제·OS 오류 분류
- 예치 0젬 파일럿

완료 기준: 실제 기기에서 선택 제한, 안전 종료, 기술 종료, 권한 거부가 정책 문구와 일치한다.

### Phase 4. 선택적 보석 예치

- `commitments` 서버 원장
- 자발적 중단 소각·안전/기술 환불
- 하루 소각 상한
- 회복 세션
- minors·구매 젬·이중 벌금 차단

완료 기준: 모든 종료 결과의 wallet ledger와 session outcome이 한 번만 정산되고 분쟁 재현 로그가 남는다.

### Phase 5. 소셜·정원 정리

- 날짜별 출석
- 실제 랭킹
- 보스 인스턴스·주간 보상 상한
- 반응형 정원·마이페이지
- 테마 실제 적용 또는 판매 중단
- 게임 4종 동선·랭킹 통일

---

## 13. 출시 수용 기준

### 13.1 타이머

- 5분, 25분, 50분, 90분 세션에서 시작·일시정지·재개·휴식·종료가 상태표와 일치한다.
- 백그라운드 1·2·10사이클 경과가 포그라운드 실행과 같은 결과를 만든다.
- 프로세스 종료 후 세션을 복원하거나 `technicalExit`로 환불·중립 정산한다.
- 완료·중단·안전·기술 종료의 보상과 기록이 서로 섞이지 않는다.
- 테스트 프리셋은 release 빌드에 존재하지 않는다.

### 13.2 외부 표시

- iOS 26+ 실제 기기에서 AlarmKit countdown이 Lock Screen, 지원 기기의 Dynamic Island, StandBy에 표시된다.
- iOS 16.1~25 실제 기기에서 Live Activity와 완료 알림이 동작한다.
- Dynamic Island 미지원 기기는 Lock Screen fallback을 제공한다.
- Android 16은 promotion 가능 시 Live Update, 불가 시 ongoing 알림으로 표시한다.
- 시작·일시정지·재개·전환·종료 후 앱과 OS surface의 상태 차이가 1초 이내다.
- 권한 거부 뒤에도 인앱 타이머는 정상 동작한다.

### 13.3 집중 잠금

- iOS에서 사용자가 선택한 앱만 Shield되고 필수 앱은 접근 가능하다.
- Android 일반 기기에서 완전 차단을 약속하지 않으며 이탈 감지 실패를 사용자 실패로 오판하지 않는다.
- 안전 종료는 두 번 이하의 동작으로 가능하고 보석·스트릭·소셜 불이익이 없다.
- 기술 종료 판단이 불명확하면 사용자에게 유리하게 환불한다.
- 보석 잔액 0에서도 잠금 모드를 사용할 수 있다.
- 음수 잔액·구매 젬 예치·스트릭 구매·이중 벌금이 불가능하다.

### 13.4 경제·데이터

- 동일 `transactionId`를 10번 호출해도 한 번만 반영된다.
- 두 기기 동시 완료·중단에도 잔액과 progression이 역행하지 않는다.
- 오프라인 큐 재시도 후 중복 보상이 없다.
- 0분·30초 이내 취소·안전 종료·기술 종료는 완료 보상을 받지 않는다.
- focusScore를 바꿔도 경제 보상이 바뀌지 않는다.

### 13.5 UI·접근성

- 모든 동작 요소가 접근성 트리에 이름·역할·상태를 제공한다.
- 큰 글자 200%에서 CTA·타이머·오류가 잘리거나 겹치지 않는다.
- 다크·라이트 모드 텍스트 대비가 기준을 충족한다.
- 작은 폰, 큰 폰, 태블릿, 세로·가로에서 Safe Area와 하단 탭이 콘텐츠를 가리지 않는다.
- 네트워크 loading·empty·error·retry 상태가 모든 Stream/Future 화면에 있다.
- 삭제·탈퇴·중단 같은 위험 동작은 결과를 명확히 설명하고 Undo 또는 확인을 제공한다.

### 13.6 품질 게이트

- `flutter analyze` 0 error·0 warning을 최소 기준으로 하고 info 감소 계획을 기록한다.
- 단위·위젯·통합 테스트가 모두 통과한다.
- Mock와 Production 두 구성에서 앱 시작·타이머·정원·마이페이지를 실행한다.
- iOS/Android 실제 기기에서 백그라운드, 잠금 화면, 권한 거부, 강제 종료를 검증한다.
- 서버 Rules emulator와 Functions 테스트에서 권한 우회·중복 정산을 검증한다.

---

## 14. 구현 영향 지도

| 영역 | 주요 파일·타깃 |
|---|---|
| 타이머 엔진 | `lib/timer/`, `lib/ui/timer/timer_view_model.dart` |
| 타이머 UI | `lib/ui/timer/timer_screen.dart`, `lib/ui/input/` |
| 활성 세션 저장 | 신규 session repository, Hive/서버 adapter |
| iOS 외부 표시 | `ios/Runner`, 신규/연결된 Widget Extension, AlarmKit bridge |
| Android 외부 표시 | `android/app`, notification adapter, manifest |
| 집중 잠금 | iOS FamilyControls/ManagedSettings/DeviceActivity extensions, Android Focus Guard adapter |
| 경제 원장 | Firebase Functions, Firestore Rules, wallet/session/commitment repository |
| 인증 | `lib/ui/auth/`, 백엔드 Custom Token endpoint |
| 소셜 | `lib/data/service/social_service.dart`, 그룹 모델·화면 |
| 접근성·디자인 | `DESIGN.md`, `lib/core/theme/`, `lib/ui/widget/` |
| 관측 | `lib/core/analytics_service.dart`, Sentry, 서버 정산 로그 |

아키텍처 원칙은 pure Dart 엔진, thin ViewModel, Provider 기반 주입, singleton service만 get_it 등록, 공통 UI 재사용을 유지한다. Timer Tab을 1주 파일럿으로 검증한 뒤 다른 탭에 확장한다.

---

## 15. 공식 플랫폼 근거

- Apple ActivityKit: [Displaying live data with Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)
- Apple AlarmKit: [AlarmKit](https://developer.apple.com/documentation/alarmkit), [Scheduling an alarm with AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
- Apple Live Activities HIG: [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities)
- Apple Family Controls: [Family Controls](https://developer.apple.com/documentation/familycontrols), [Requesting authorization](https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization%28for:%29), [Distribution entitlement](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement)
- Apple Managed Settings: [Managed Settings](https://developer.apple.com/documentation/managedsettings)
- Android Live Updates: [Live Update notifications](https://developer.android.com/develop/ui/views/notifications/live-update)
- Android notification permission: [Notification runtime permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission)
- Android Lock task: [Lock task mode](https://developer.android.com/work/dpc/dedicated-devices/lock-task-mode)
- Android UsageStats: [UsageStatsManager](https://developer.android.com/reference/android/app/usage/UsageStatsManager)
- Google Play AccessibilityService policy: [Use of the AccessibilityService API](https://support.google.com/googleplay/android-developer/answer/10964491?hl=en)
- Google Play sensitive APIs policy: [Permissions and APIs that access sensitive information](https://support.google.com/googleplay/android-developer/answer/16558241?hl=en)

---

## 16. 최종 결정 요약

1. 앱은 4탭을 유지하고 타이머를 홈으로 둔다.
2. 시작은 한 번 탭이며 일일 목표·주제·각오는 시작을 막지 않는다.
3. iOS 26+는 AlarmKit, iOS 16.1~25는 ActivityKit, Android 16+는 Live Update를 사용한다.
4. iOS는 선택 앱 제한, Android 소비자 앱은 집중 가드로 제공하며 완전 차단을 약속하지 않는다.
5. 보석은 성공 구매가 아니라 선택적 사전 예치다.
6. 자발적 중단만 예치금을 소각하고, 안전·기술 종료는 환불·중립 처리한다.
7. 중단은 부분 기록만 남기며 완료 보상·퀘스트·스트릭·보스·랭킹에는 반영하지 않는다.
8. 서버 권위 원장·인증 보안·0분 파밍·타이머 복원을 해결하기 전에는 잠금 벌금을 출시하지 않는다.
9. 레트로 픽셀 정체성은 유지하되 본문 가독성·의미 구조·접근성을 우선한다.
10. Timer Tab 파일럿의 실제 기기 검증을 통과한 뒤 소셜·정원 확장을 진행한다.
