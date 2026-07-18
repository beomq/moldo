# moldo release readiness audit — approval gate

status: approved
pending_action: await explicit start-work approval for `.omo/plans/moldo-release-readiness-audit.md`
intent: clear
review_required: false
tier: HEAVY
approved-at: 2026-07-14

## Components ledger

| ID | Outcome | Status | Evidence |
|---|---|---|---|
| C1 | Reproducible Android/iOS release, CI, signing, configuration | NO-GO | `android/app/build.gradle:56-61`, `.gitignore:48-50`, local build/analyze/test outputs |
| C2 | Secure login/session/backend authority | NO-GO | `lib/main.dart:38-49`, `lib/ui/auth/auth_gate.dart:130-165`, missing rules |
| C3 | Correct timer lifecycle, persistence, rewards, notifications | NO-GO | `lib/ui/timer/timer_view_model.dart:308-920`, simulator/E2E evidence |
| C4 | Correct groups, attendance, boss, feed and data integrity | NO-GO | `lib/data/service/social_service.dart:226-420`, model/service audit |
| C5 | Correct four-game lifecycle, score, group routing and reward behavior | NO-GO | `lib/ui/settings/game_zone_screen.dart:125-170`, `lib/game/game_engine.dart:270-365` |
| C6 | No screen breakage across state/viewport/theme/locale/accessibility matrix | UNVERIFIED/NO-GO | UI state inventory, no golden suite, simulator login/mock screenshots |

## Evidence-backed brief

- Local compilation is possible, but production signing and clean-checkout reproduction fail.
- 49 unit/widget tests pass; analyzer, formatting and device E2E gates fail.
- Production login UI launches and Google native handoff opens; successful provider authentication and UID continuity remain unverified.
- `ENV=mock` launches into a reproducible `[core/no-app]` Red Screen from unguarded Firebase Analytics/Auth access.
- P0 defects exist in auth, client-authoritative rewards, group boss settlement, timer accounting/background behavior, Card Match async lifecycle, and Android signing/CI configuration.
- Visual QA is not passable because the complete screen-state matrix has no deterministic harness or fresh screenshots; numerous fixed Row/height/dial layouts are high-risk.

## Planned approach after approval

1. Establish a clean, reproducible release baseline without overwriting current user changes: inventory intended tracked files, secret injection, CI, signing, entitlements, and rules emulator.
2. Make startup/auth fail closed and provider identities server-verifiable; redesign logout/deletion/account-local storage lifecycle.
3. Move permission, score, damage, reward and boss/attendance integrity to server-authoritative contracts with idempotency and rules tests.
4. Repair timer state accounting, background/OS-kill persistence, minimum valid session, atomic reward/outbox behavior and notification schedule.
5. Repair all four game lifecycle/routing/exploit paths and add widget/E2E tests.
6. Add deterministic UI fixtures, overflow assertions, golden captures and real-device Patrol flows across every enumerated state and viewport.
7. Finish format/analyzer/build/sign/archive/TestFlight/Play gates, then run a final parallel compliance, code-quality, real-device QA and scope-fidelity wave.

## Verification strategy

- TDD for every behavioral defect, including mutation proof for already-correct boundaries.
- Firestore emulator tests for UID/role/field/value/idempotency rules.
- Flutter widget/golden tests with 320×568, 393×852, 412×915@2.0 text, landscape, tablet and keyboard-inset profiles.
- Patrol on Android+iOS for auth, timer foreground/background/kill, groups, games and account switching/deletion.
- Real signed Android AAB and iOS archive smoke installs; CI must recreate Firebase config from secrets and reject debug signing.
- Evidence saved under `.omo/evidence/moldo-release-readiness-audit/<todo-id>/` with exact command logs, screenshots and cleanup receipts.

## Approval gate

Approved by the user on 2026-07-14. This authorizes writing the plan file only and does not authorize product-code implementation.
