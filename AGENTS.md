<claude-mem-context>
# Memory Context

# [moldo] recent context, 2026-07-11 12:14am GMT+9

Legend: 🎯session 🔴bugfix 🟣feature 🔄refactor ✅change 🔵discovery ⚖️decision
Format: ID TIME TYPE TITLE
Fetch details: get_observations([IDs]) | Search: mem-search skill

Stats: 37 obs (8,928t read) | 892,615t work | 99% savings

### May 29, 2026
677 4:48p 🔵 몰두(Moldo) 앱 — 핵심 콘셉트 및 시스템 구조 정리
680 " 🔵 moldo 앱 전체 아키텍처 — 5탭 구조 및 핵심 시스템 확인
681 " 🔵 TimerViewModel — 랜덤 휴식, 스트릭, EXP/젬/레벨 성장 시스템 구현 확인
682 " 🔵 MoldoGroup 모델 — 소셜 모임에 보스몬스터 배틀·출석체크·강퇴·게임스코어 보드 구현
683 " 🔵 게임존 3종 — Flame 기반 집중력 강화 미니게임 구현 (잡념브레이커·스트루프·호흡플로우)
679 4:49p 🔵 Moldo Flutter 앱 — 전체 아키텍처 및 코드베이스 구조 파악
684 4:51p 🔵 Moldo 보상경제 — EXP/젬/스트릭 수식 및 퀘스트 보상 구조 코드 확인
685 " 🔵 Moldo 데이터 정합성 리스크 — 보스보상이 현재 기기 1인에게만 지급
686 " 🔵 Moldo 이중 레벨 시스템 — garden_level(EXP 기반)과 roadmap level(누적일 기반) 병존
687 " 🔵 Moldo 몰두 포인트 랭킹 — 임시 Mock 공식이 프로덕션에 그대로 노출
688 " 🔵 Moldo Firebase/Mock 서비스 전환 — forceMockService 플래그 및 GameZoneScreen 하드코딩 Mock
689 4:52p 🔵 moldo 앱 — 핵심 개념 및 시스템 목적 재정리
690 4:58p ✅ moldo 제품 기획서 v1.1 작성 — Hive → 서버 전환 반영
S99 moldo_기획서.md §3.6 신설 — 타이머 시작/휴식 흐름 전면 개선안 (May 29 at 4:58 PM)
S98 moldo 제품 기획서 v1.1 작성 — Hive → 서버 전환 반영 (May 29 at 4:58 PM)
691 5:27p 🔵 moldo 타이머 설정 UI — study_time_input_screen.dart 구조 파악
692 5:29p 🔵 moldo 타이머 UX 마찰점 — 설정 surface 3곳 분산 및 자동/수동 휴식 모델 혼재
693 5:36p ✅ moldo_기획서.md v1.2 업데이트 — 타이머 흐름 개선안 반영
694 5:37p 🟣 moldo_기획서.md §3.6 신설 — 타이머 시작/휴식 흐름 전면 개선안
### May 30, 2026
695 12:52a 🔵 moldo 앱 — GroupCreateDialog 전체 구조 파악
696 12:54a 🔵 moldo 소셜 피드 — meetTime·penaltyGems·checkedIn 소비 구조 파악
697 1:00a 🔵 moldo Flutter 앱 — 색상/테마 하드코딩 현황 조사
698 1:03a ⚖️ moldo — 모임 일정 자유화 + 전역 토스트 + 디자인 시스템 토대 설계 확정
699 1:10a 🔵 social_feed_screen.dart — 모임 설정 다이얼로그 및 약속 시간 리마인더 구현
S100 social_feed_screen.dart — 모임 설정 다이얼로그 및 약속 시간 리마인더 구현 (May 30 at 1:10 AM)
700 1:36a ⚖️ 집중 타이머 앱 — 휴식 주기 및 성장 필요성 설계 논의
701 1:37a 🔵 moldo 타이머 — SessionConfig 구조 및 성장 추천 로직 파악
702 11:14a 🔵 moldo Flutter 앱 — 타이머 백그라운드 버그 조사 시작: 아키텍처 파악
703 11:36a 🔵 타이머 백그라운드 복귀 시 시간 불일치 버그 + 실시간 알림 요구사항 확인
704 11:38a 🟣 NotificationManager에 OS 알림 권한 요청 메서드 추가
705 " 🔴 타이머 드리프트 수정 — 벽시계(wall-clock) 기반 재계산으로 교체
706 11:39a 🔴 타이머 백그라운드 시간 드리프트 수정 — inactive 상태 무시 및 백그라운드 진입 시 타이머 즉시 취소
707 " 🟣 백그라운드 실시간 진행 중 알림 — realtimeNotificationEnabled 토글 적용
708 " 🔴 TimerViewModel 백그라운드 진입 시 실시간 알림 토글 최신값 동기 반영
709 11:40a 🟣 설정 화면에 실시간 알림 토글 추가 — SettingsViewModel + SettingsScreen
712 11:41a 🔴 TimerViewModel 백그라운드 진입 시 잔여 시간 드리프트 수정
713 12:15p 🔵 moldo 타이머 — 포그라운드·백그라운드 알림 분기 구조 확인
714 12:20p 🔵 AndroidManifest.xml — 알림 관련 권한 전무 확인
715 12:21p 🔵 NotificationManager 전체 구조 확인 — 사운드·진동 미설정 상태
716 " 🟣 타이머 주요 전환점 알림 — showAlarmNotification / scheduleAlarmNotification으로 교체

Access 893k tokens of past work via get_observations([IDs]) or mem-search skill.
</claude-mem-context>

<!-- Architecture Consensus (2026-05-30) -->
<moldo-architecture-principles>
**재사용성 우선 Pragmatic Layered Architecture**
비즈니스 로직은 pure Dart 엔진으로 분리하고 ViewModel은 thin binder만 담당. get_it은 싱글톤 서비스만 등록, ViewModel 주입은 Provider 사용. 공통 UI는 Atomic Design 기반 재사용 컴포넌트로 만들고 디자인 시스템 통합. 관측/테스트/배포는 기본 탑재(GA4·Sentry·FPM·Shorebird·Patrol). Pilot-first로 Timer Tab 1주 검증 후 확장. 모든 신규 위젯·로직·테마는 재사용 가능하게 설계하며 중복 코드 생성 금지.
</moldo-architecture-principles>