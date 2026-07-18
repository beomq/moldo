---
slug: moldo-release-readiness-audit
status: approved-for-plan
intent: clear
pending-action: write .omo/plans/moldo-release-readiness-audit.md
approach: secure the release boundary first, then restore core-domain correctness, then prove every user-visible state on signed Android/iOS artifacts
plan_path: .omo/plans/moldo-release-readiness-audit.md
approval-reaffirmed-at: 2026-07-18
---

# Draft: moldo-release-readiness-audit

## Components (topology ledger)
<!-- Lock the SHAPE before depth. One row per top-level component that can succeed or fail independently. -->
| id | outcome | status | evidence path |
| --- | --- | --- | --- |
| C1 | Reproducible CI, production Firebase injection, Android/iOS signing and store artifacts | active | `android/app/build.gradle:56-61`, `.gitignore:48-50`, release audit output |
| C2 | Fail-closed authentication, verified provider identity, account/session/data lifecycle | active | `lib/main.dart:38-69`, `lib/ui/auth/auth_gate.dart:25-398`, `lib/ui/settings/settings_view_model.dart:35-54` |
| C3 | Correct timer phase accounting, background/kill recovery, idempotent rewards and notifications | active | `lib/ui/timer/timer_view_model.dart:308-920`, simulator/E2E evidence |
| C4 | Secure and consistent groups, attendance, boss, feed and membership state | active | `lib/data/service/social_service.dart:139-654`, `lib/data/model/moldo_group.dart:13-121` |
| C5 | Correct four-game lifecycle, score integrity, navigation and group routing | active | `lib/ui/settings/game_zone_screen.dart:125-180`, `lib/game/game_engine.dart:1-410` |
| C6 | No broken screens across state, viewport, text scale, locale, theme, keyboard and orientation | active | UI inventory in `.omo/drafts/moldo-release-readiness-audit-gate.md` and cited widget files |

## Open assumptions (announced defaults)
<!-- Record any default you adopt instead of asking, so the user can veto it at the gate. -->
| assumption | adopted default | rationale | reversible? |
| --- | --- | --- | --- |
| Release targets | Android and iOS both gate release | Deployment docs claim both stores and platform defects differ | yes |
| Backend authority | Firebase Auth + callable Cloud Functions/transactions + versioned Firestore Rules own identity, rewards, boss and attendance mutations | Client authority cannot enforce anti-replay or cross-user invariants | yes, behind service interface |
| Mock mode | Test/debug-only, dependency-injected and impossible in production builds | Silent production fallback hides outages and currently crashes | yes |
| Timer recovery | Persist a versioned active-session snapshot and reconcile from wall clock on resume/cold start | Core timer must survive OS kill without phantom notifications | yes |
| Test strategy | Failing-first TDD for behavior, emulator integration for backend rules, golden/widget tests for layout, Patrol for device flows | Current engine-only tests miss wiring/runtime defects | yes |
| Release readiness | No feature hiding, mock substitution, warning suppression or scope reduction can make a gate pass | User requested full group, game and timer readiness | yes |

## Findings (cited - path:lines)

- Production-default iOS Simulator launch showed the login screen and Google native handoff; successful authentication/UID continuity remains unverified.
- `ENV=mock` reproduced `[core/no-app]` Red Screen via `FirebaseAnalytics.instance -> AnalyticsService -> TimerViewModel`; other unguarded `FirebaseAuth.instance` calls also failed (`lib/core/analytics_service.dart:10-15`, `lib/ui/timer/timer_view_model.dart:22`, `lib/ui/settings/game_zone_screen.dart:125-129`).
- `flutter test --no-pub --reporter expanded` passed 49 tests, but `flutter analyze --no-pub` failed with 175 issues and device E2E could not start because `package:integration_test` is absent (`pubspec.yaml`, `integration_test/timer_flow_test.dart:1-50`).
- Android release builds but uses `signingConfigs.debug`; Firebase generated files and current workflows/assets are ignored or untracked, so clean CI cannot reproduce the local artifact (`android/app/build.gradle:56-61`, `.gitignore:48-50`).
- Kakao/Naver create deterministic Firebase email/password credentials without trusted provider-token verification; Firebase initialization failure routes into the app body (`lib/ui/auth/auth_gate.dart:29-32,130-165,233-302`).
- Firestore rules/indexes/emulator tests are absent while client methods accept caller-provided uid, damage, score and absolute reward values (`lib/data/service/social_service.dart:230-354,569-601`).
- Timer phase alternation is corrupted by paused-break/background paths; foreground/background completion semantics differ; zero-minute sessions receive rewards; active sessions are memory-only (`lib/ui/timer/timer_view_model.dart:308-474,510-710,760-920`, `lib/timer/timer_engine.dart:96-128`).
- Attendance/pass state has no date dimension; duplicate server check-in can still mutate local gems; boss reward transaction reads after writes and uses reusable boss name as ledger key (`lib/data/model/moldo_group.dart:13-35`, `lib/data/service/social_service.dart:261-307,358-420,502-527`).
- GameZone routes through stale Hive `active_group_id`; score/damage are client-authoritative; Card Match delayed continuation can null-assert after restart; Breathe accepts ten taps in one cycle (`lib/ui/settings/game_zone_screen.dart:125-170`, `lib/game/game_engine.dart:197-221,281-365`, `lib/ui/settings/game/card_match_game.dart:60-104`).
- No golden/screenshot regression suite exists; high-risk rigid layouts are cited in timer, group, game, My Page, Garden and Settings widgets (`lib/ui/timer/timer_screen.dart:1046-1065,1684-1727`, `lib/ui/social/social_feed_screen.dart:769-984,1286-1297,2011-2149`, `lib/ui/settings/game/card_match_game.dart:128-236`).
- Metis gap analysis verdict: REVISE. Folded requirements: canonical approved state; per-todo owned paths/evidence/cleanup contract; clean-clone config/signing proof; frozen authenticated/idempotent server commands; complete auth/timer/concurrency/four-game matrices; 105-state UI manifest; signed artifact install proof. The first Metis lane was terminated after four silent waits and is recorded as inconclusive, not approval; the bounded replacement returned the actionable verdict.

## Decisions (with rationale)

- Fix release reproducibility and trust boundaries before domain fixes so every later test executes the same production-shaped code path.
- Split the oversized social/timer service behavior only where required to establish pure engines, typed repositories and server-authoritative commands; do not perform cosmetic refactors.
- Use one immutable `groupId`/`raidId`/`runId` per command and idempotency ledger per mutation; displayed names are never identifiers.
- Hydrate account state from server after auth and bind every Hive box/session snapshot to the current Firebase UID; account switching closes prior boxes before opening new ones.
- Preserve all six components in scope; release remains blocked until every final gate passes on both mobile platforms.
- Background contract: while foregrounded, focus and break may auto-chain; in background, only the current focus and its already-selected break are reconciled from a persisted wall-clock timeline. A new focus cycle never begins invisibly after that break; the break-end notification asks the user to reopen/confirm. This avoids pretending iOS/Android can execute unlimited Dart cycles while suspended.
- Rewardable timer threshold: fewer than 60 actual focused seconds is an aborted session with no EXP, gems, quests, streak, group damage or daily-goal credit.
- Attendance identity: `groupId + localDate + uid` using the group's stored IANA timezone (`Asia/Seoul` default); the server derives the date and lateness from server time.
- Game authority: server issues a run ID, seed/config and expiry; the client submits timestamped inputs; server replays bounded per-game rules and derives accepted score/damage. A displayed score is never trusted as the economic value.
- Timer authority: server issues a start receipt and replays ordered focus/pause/resume/deadline/finish commands to derive credit. Client totals are ignored; unverifiable offline transitions restore history only and produce no economy, streak, quest or raid effects.
- Store deployment is outside this plan: prove signed artifacts, validation and physical-device install; do not upload or release to Play/App Store/TestFlight without separate explicit authority.

## Scope IN

- Android/iOS clean builds, CI, signing, Firebase configuration injection, Firestore rules/emulator, Apple entitlement and TimerWidget target.
- Auth startup, provider login, biometrics, session restore, logout, account deletion, account switching and per-user local storage.
- Timer configuration, all phases, pause/resume, foreground/background/cold start/OS kill, persistence, rewards, streaks, quests, notifications and group attack integration.
- Group create/join/invite/approval/detail/settings/attendance/pass/kick/leave/delete/guestbook/rankings/boss/reward and 11+ member behavior.
- Slasher, Stroop, Card Match and Breathe discovery, lifecycle, scoring, persistence, group routing, accessibility and anti-replay behavior.
- Complete user-visible screen/state inventory across compact/large/tablet, portrait/landscape, KO/EN, light/dark, text scale and keyboard inset.

## Scope OUT (Must NOT have)

- No new product features, redesigned economy values, new game types or broad visual redesign.
- No disabling/hiding groups, games, login providers, orientation support or notifications as a substitute for correctness.
- No production Mock fallback, client-authoritative reward/damage path, debug signing, plaintext provider secret, lint suppression, skipped tests or weakened assertions.
- No destructive cleanup, reset or overwrite of the user's heavily dirty worktree; execution must checkpoint intended paths and isolate unrelated changes.

## Open questions

- None. User approved the evidence-backed approach on 2026-07-14.

## Approval gate
status: approved
approved-at: 2026-07-14
reaffirmed-at: 2026-07-18
<!-- When exploration is exhausted and unknowns are answered, set status: awaiting-approval. -->
<!-- That durable record is the loop guard: on a later turn read it and resume at the gate instead of re-running exploration. -->
