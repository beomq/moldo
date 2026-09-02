# moldo-release-readiness-audit - Work Plan

## TL;DR (For humans)
**What you'll get:** Android와 iOS에서 실제 출시 가능한 앱을 만들기 위한 전체 실행안입니다. 로그인과 데이터 권한을 잠그고, 타이머·모임·4개 게임의 정합성과 악용 가능성을 수정한 뒤, 모든 주요 화면과 실제 서명 앱을 자동 검증합니다.

**Why this approach:** 현재 앱은 빌드 자체보다 인증·보상 권한·동시성·백그라운드 복구가 더 큰 위험입니다. 먼저 서버가 신원과 보상을 책임지는 공통 계약을 고정해야 타이머·모임·게임을 서로 다른 방식으로 다시 깨뜨리지 않고 병렬로 고칠 수 있습니다.

**What it will NOT do:** 문제 기능을 숨기거나 Mock으로 대체해 출시 가능해 보이게 만들지 않습니다. 디자인 전체를 새로 만들거나 경제 수치를 재설계하지 않습니다. 별도 승인 없이 앱스토어에 업로드하거나 기존 작업 내용을 정리·초기화하지 않습니다.

**Effort:** XL
**Risk:** High - 인증·보상·데이터 구조·모바일 백그라운드·서명까지 함께 바뀌며 두 플랫폼 실기기 검증이 필요합니다.
**Decisions to sanity-check:** Android와 iOS를 동시에 출시 기준으로 삼습니다. 60초 미만 집중과 서버가 검증할 수 없는 오프라인 전환 기록은 보상 없는 이력으로 처리합니다. 백그라운드에서는 현재 집중과 이미 정해진 휴식까지만 복원하고 다음 집중은 앱 재진입 후 확인받습니다. 게임 점수는 서버가 발급한 실행 정보와 입력 기록으로 재검산합니다.

**Ownership:** Codex는 저장소 코드·테스트·Rules/Functions·CI·문서·검증 증거를 담당합니다. 사용자는 외부 콘솔의 credential 회전, 서명 자산과 실기기 접근 제공, 법적·스토어 공개 결정, 실제 업로드/출시 승인만 담당합니다. 비밀값은 채팅이나 Git에 전달하지 않고 CI/로컬 보안 저장소에 직접 등록합니다.

Your next move: 이 계획으로 작업을 시작하거나, 시작 전에 이중 고정밀 리뷰를 요청하세요. Full execution detail follows below.

---

> TL;DR (machine): XL/high-risk Android+iOS release-hardening plan covering reproducible signing/CI, fail-closed verified auth, server-authoritative commands, timer/group/game correctness, 105-state visual QA and signed-device proof.

## Scope
### Must have
- A clean-checkout Android/iOS build path that reconstructs non-secret Firebase configuration, injects secrets from CI/local secure stores, produces a release-signed AAB and signed IPA, and fails closed when required configuration is absent.
- Auth startup that never enters the app body without initialized trust services and a valid Firebase session; verified Google/Apple/Kakao/Naver identity; correct biometric semantics; UID-bound Hive/session lifecycle; reliable logout and account deletion.
- Versioned, authenticated, idempotent server commands for attendance, membership, timer completion, game completion, boss damage/reward and profile economy mutations, protected by versioned Firestore Rules and emulator concurrency/replay tests.
- A pure Dart timer state machine with versioned active-session snapshots, wall-clock reconciliation, deterministic foreground/background semantics, 60-second minimum reward threshold, exactly-once reward/outbox writes and correct notification scheduling/cleanup.
- Correct create/join/invite/approval/attendance/pass/kick/leave/delete/feed/ranking/boss behavior, including daily reset, 11+ members, stale roles, timeout retries and simultaneous final-hit settlement.
- Correct Slasher, Stroop, Card Match and Breathe lifecycle, restart/dispose/background behavior, server-issued run identity, server-replayed score, group routing and accessible controls.
- A deterministic 105-state UI fixture manifest and golden/widget/Patrol coverage across compact, standard, large, tablet, portrait, landscape, KO/EN, light/dark, text scale 1.0/1.3/2.0 and keyboard-inset profiles.
- Analyzer, formatting, unit/widget/emulator/Patrol gates and signed-artifact physical-device smoke evidence for both Android and iOS.

### Must NOT have (guardrails, anti-slop, scope boundaries)
- Do not hide or disable login providers, groups, games, orientation, notifications or failing screens to obtain green checks.
- Do not permit Mock fallback, client-authoritative UID/score/damage/reward, debug signing, plaintext provider secrets, warning suppression, skipped tests, weakened assertions or best-effort success UI.
- Do not add unrelated product features, economy rebalance, broad visual redesign, new games or speculative abstraction.
- Do not use `git reset`, `git clean`, blanket stash, checkout-overwrite or destructive cleanup; preserve every pre-existing dirty/untracked path and validate each todo against an owned-path allowlist.
- Do not upload, publish or roll out Play/App Store/TestFlight artifacts without separate explicit authorization.

## Verification strategy
> 모든 검증 실행과 증거 수집은 에이전트가 수행합니다. 사람은 아래 Ownership 표의 외부 계정·비밀·법적 결정·배포 승인만 제공하며, 테스트 절차를 대신 수행하지 않습니다.
- Test decision: failing-first TDD with `flutter_test` for Dart/widget behavior, Firebase Emulator Suite tests for auth/functions/rules/concurrency, golden tests for layout, and Patrol for real Android/iOS flows. Mechanical signing/config changes use mutation proof: intentionally point validation at debug/missing config, capture failure, restore production configuration, capture pass.
- Evidence root: `.omo/evidence/moldo-release-readiness-audit/task-N/`, replacing `N` with the todo number.
- Every todo must create `git-status.before`, `scope-snapshot.before.json`, `red.log`, `green.log`, `qa-happy.log`, `qa-failure.log`, `owned-paths.txt`, `scope-check.log`, and `cleanup.log`; visual/device todos also create fresh PNGs and `manifest.json`.
- Todo 1 consumes the already checked `.omo/plans/moldo-release-readiness-audit-owned-ranges.yaml`; workers cannot author or widen their own allowlist. The manifest uses exact existing paths plus qualified AST symbols or literal start/end anchors, and typed `new_files_under` prefixes only for files absent at planning time; globs, prose scopes and ellipses are forbidden. `scripts/qa/source_snapshot.dart capture` copies the exact current bytes (tracked, modified and untracked) into an isolated baseline with SHA-256 manifest, HEAD→baseline user patch and protected-hunk map. Every todo edits an isolated export of that baseline plus previously accepted plan patches, emits one binary patch, and runs `verify-patch` against the frozen manifest. `apply-patch` touches the shared worktree only when every current preimage hash equals the expected prior manifest; otherwise it stops without writing. This makes the exact uncommitted source reproducible for Todo 32 and prevents unrelated/user bytes outside planned hunks from being overwritten.
- Before production edits, each behavior todo captures RED for the correct assertion. Existing-correct/test-only boundaries use a temporary mutation, capture the assertion failure, revert only that mutation with `apply_patch`, then capture GREEN.
- Deterministic clocks/faults are restricted to `test/support` and `functions/test/support` or emulator-only environment detected by Firebase Emulator Suite. Device permission/network failures use explicit OS commands or a QA-only emulator endpoint. `scripts/ci/verify_production_bundle.dart` scans final app/Functions artifacts for test-control sentinel strings and must exit 0; production code cannot accept time/fault override headers or dart-defines.
- Common final commands: `dart format --output=none --set-exit-if-changed lib test integration_test functions scripts`, `flutter analyze --no-pub`, `flutter test --no-pub --reporter expanded`, Functions/Rules emulator tests, both Patrol device runs, signed AAB/IPA validation and physical installs.

## Execution strategy
### Parallel execution waves
> Target 5-8 todos per wave. Fewer than 3 (except the final) means you under-split.

1. **Wave 1 — safety and reproducible baseline (Todos 1-5):** establish the dirty-worktree/evidence contract, clean-checkout config, CI, Android signing and iOS capabilities/signing. Todos 2 and 4 may run in parallel after Todo 1; Todo 5 extends Todo 4's signing schema/materializer and therefore starts only after Todo 4; Todo 3 consumes all validation hooks.
2. **Wave 2 — trust boundary and contract freeze (Todos 6-10):** define typed command/idempotency contracts, Functions/emulator infrastructure, fail-closed startup, provider verification and per-UID account lifecycle. Todo 6 precedes 7-10; Todos 8-10 may parallelize after 7.
3. **Wave 3 — group/backend integrity (Todos 11-15):** date attendance, membership/invite state, atomic raid settlement, feed/member query correctness and adversarial rules/concurrency tests. Todos 11-13 begin after Wave 2; Todo 14 starts only after Todo 17 freezes notification scheduling, and Todo 15 integrates 11-14.
4. **Wave 4 — timer correctness (Todos 16-20):** pure state machine/snapshot, background timeline, server completion/reward, multi-device history and end-to-end timer UI. Todo 16 starts alongside Wave 3 so Todo 17 can unblock group schedule reminders in Todo 14; Todo 18 consumes the frozen raid command but need not wait for group UI.
5. **Wave 5 — four-game correctness (Todos 21-25):** server-issued/replayed game runs, correct group routing, Slasher/Stroop lifecycle, Card Match cancellation and Breathe per-cycle scoring/accessibility. Todo 21 precedes 22-25; Todos 23-25 may run in parallel.
6. **Wave 6 — complete visual matrix (Todos 26-30):** create the 105-state fixture/golden harness, then verify auth/shell, timer, groups and games/My Page/Garden/Settings. Todos 27-30 parallelize after 26 and the corresponding product waves.
7. **Wave 7 — signed release proof (Todos 31-34):** execute a strict chain: full quality/coverage gates → signed artifact verification/install → black-box journeys against those installed artifacts → release docs/observability/rollback/evidence consolidation. These tasks do not parallelize because each consumes the exact artifact/evidence digest from the previous task.

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| 1 | — | 2-34 | — |
| 2 | 1 | 3,8,31-34 | 4,5 |
| 3 | 1,2,4,5 | 31-34 | — |
| 4 | 1 | 3,5,32 | 2 |
| 5 | 1,4 | 3,32 | 2 |
| 6 | 1,2 | 7-25 | — |
| 7 | 6 | 8-25,31 | — |
| 8 | 2,6,7 | 9,10,20,27,31-34 | 11-14 after 7 |
| 9 | 8 | 10,27,33 | — |
| 10 | 8,9 | 20,27,31-34 | 11-14 |
| 11 | 6,7,10 | 15,29,31-34 | 12-14,16-19,21 |
| 12 | 6,7,10 | 15,22,29,31-34 | 11,13,14 |
| 13 | 6,7 | 15,18,22,29,31-34 | 11,12,14 |
| 14 | 6,7,10,17 | 15,29,31-34 | 18,19 |
| 15 | 11-14 | 20,29,31-34 | 23-25 |
| 16 | 6,7,8,10 | 17-20,28,31-34 | 11-14,21 |
| 17 | 16 | 14,20,28,31-34 | 11-13,18,19 |
| 18 | 6,7,13,16 | 20,28,31-34 | 17,19 |
| 19 | 10,16,18 | 20,28,31-34 | 17 |
| 20 | 15-19 | 28,31-34 | 23-25 |
| 21 | 6,7 | 22-25,30,31-34 | 11-19 |
| 22 | 12,13,21 | 30,31-34 | 23-25 |
| 23 | 21 | 30,31-34 | 24,25 |
| 24 | 21 | 30,31-34 | 23,25 |
| 25 | 21 | 30,31-34 | 23,24 |
| 26 | 8,10,15,20,22-25 | 27-34 | — |
| 27 | 26 | 31-34 | 28-30 |
| 28 | 20,26 | 31-34 | 27,29,30 |
| 29 | 15,26 | 31-34 | 27,28,30 |
| 30 | 22-26 | 31-34 | 27-29 |
| 31 | 3,7,15,20,22-30 | 32,34,F1-F4 | — |
| 32 | 3-5,31 | 33,34,F1-F4 | — |
| 33 | 20,27-32 | 34,F1-F4 | — |
| 34 | 31-33 | F1-F4 | — |

### Ownership and required handoffs

| Owner | Required work | Handoff / completion evidence |
| --- | --- | --- |
| Codex | 현재 HEAD와 제외된 dirty 경로를 기준으로 Todo 1의 provenance를 다시 고정하고, 모든 제품 코드·테스트·Firebase Rules/Functions·마이그레이션·CI·관측성·접근성·문서를 구현합니다. | 각 Todo의 RED/GREEN/QA/scope/cleanup 증거와 계획에 명시된 커밋 후보. |
| Codex | 제공된 보안 자산을 출력·커밋하지 않고 materializer/CI secret reference만 연결하며, Android/iOS signed artifact와 실제 표면 QA를 실행합니다. | secret scan 0건, 서명 검증 결과, 설치·실행 action log, F1-F4 승인. |
| User | Naver 노출 secret을 즉시 revoke/rotate하고 Kakao/Naver/Google/Apple 콘솔의 production app, redirect URI, Firebase provider 연결을 소유자 권한으로 확정합니다. 새 비밀은 Git/채팅이 아니라 CI secret 또는 로컬 keychain에 직접 입력합니다. | 기존 secret 폐기 확인, provider별 production 설정 완료 표시, 값이 제거된 redacted 설정 목록. |
| User | Android upload keystore/password/cert SHA-256, Apple Team ID·배포/개발 인증서·프로비저닝 프로파일, Firebase/CI 권한, Android/iOS 물리 QA 기기를 안전한 저장소와 실행 환경에 제공합니다. | 계획의 환경변수 이름별 존재 확인(값 비공개), 연결된 device ID, 접근 가능한 test account. |
| User | 개인정보처리방침의 사업자/연락처·보유기간·삭제 절차, App Store privacy label, Play Data Safety, exact-alarm/full-screen intent 정책 선택을 승인합니다. | 승인된 정책 문안/URL과 store declaration 체크리스트. |
| User | UID/소셜 계정 마이그레이션 및 데이터 정리 정책을 승인하고, F1-F4가 모두 통과한 뒤 Play/App Store/TestFlight 업로드·출시 여부를 별도로 승인합니다. | 마이그레이션 결정 기록과 명시적 release approval. 승인 전 업로드 금지. |

Handoff rule: 사용자 입력이 필요한 Todo는 필요한 환경변수 이름과 콘솔 위치만 요청하고 값 자체를 수집하지 않습니다. 외부 자산이 없으면 해당 Todo는 `BLOCKED(owner prerequisite)`로 남지만, 다른 독립 Todo는 계속 진행합니다.

## Todos
> Implementation + Test = ONE todo. Never separate.

### Wave 1 — Safety and reproducible baseline

- [ ] 1. Freeze exact source provenance, owned ranges and evidence guard before any product edit (C1)
  What to do / Must NOT do: add `scripts/qa/source_snapshot.dart` and `test/scripts/source_snapshot_test.dart`, consuming the pre-approved `.omo/plans/moldo-release-readiness-audit-owned-ranges.yaml` exactly as checked. Commands: `capture` stores exact current tracked/modified/untracked bytes, SHA-256 manifest, HEAD→baseline binary patch and initial user-hunk map; `export` reconstructs baseline plus accepted ordered todo patches into an isolated work directory; `verify-patch` rejects paths/symbol ranges outside the frozen manifest and deletion/modification of protected initial user hunks outside those ranges; `apply-patch` requires expected preimage hashes and atomically applies only the verified patch. Before capture, `validate-ownership` must reject duplicate task IDs, unknown keys, glob metacharacters, missing qualified symbols/anchors, nonexistent existing paths and any unapproved manifest digest. Workers may not edit the ownership manifest. Generated/cache/evidence roots are excluded. Never modify, stash, reset, clean or clone only HEAD.
  Parallelization: Wave 1 | Blocked by: none | Blocks: 2-34.
  References: `.omo/drafts/moldo-release-readiness-audit.md` Scope OUT; checkpoint HEAD `b1b9398` plus the explicitly excluded untracked secret/generated/unrelated paths; `scripts/check_coverage.dart` for repository script style. Any previous baseline predating `b1b9398` is stale and must not be reused.
  Acceptance criteria: this is an existing-correct boundary at checkpoint HEAD `b1b9398`, so use mutation proof instead of claiming the tool is absent. In a disposable Todo 1 export, temporarily change `verify-patch` to accept one unlisted path and bypass one stale-preimage comparison; `flutter test --no-pub test/scripts/source_snapshot_test.dart --plain-name 'rejects unlisted path and stale preimage' --reporter expanded` must fail on both assertions. Revert only the disposable mutation, then the full focused test is GREEN and proves exact reconstruction of modified/untracked/Korean/space/binary files; allowed in-range patch passes; self-widened manifest, unlisted path, out-of-range/protected-hunk edit and stale preimage each exit non-zero before shared-worktree write. Before capture, ownership digest validation/classification must pass, then capture fresh `source-baseline-v5`; baselines v1-v4 and manifests predating `b1b9398` are forbidden.
  QA scenarios: happy: export fixture baseline, modify only frozen owned range, verify/apply to matching destination and compare checksum manifest byte-for-byte. Failure: change destination after verification and attempt apply; command exits 1 `stale_preimage`, destination remains byte-identical. Also try deleting a protected user hunk and editing the manifest; both fail. Remove fixture/export directories but retain real baseline/evidence. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-1/`.
  Commit: N | draft `test(release): add dirty-worktree scope guard`.

- [ ] 2. Make Firebase/environment configuration reproducible and production fail-closed (C1, C2)
  What to do / Must NOT do: replace the mock `lib/firebase_options.dart` with the real FlutterFire-generated Android/iOS client config and track it plus `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist` because Firebase client identifiers are not server secrets. Remove their ignore entries. Add `lib/core/app_environment.dart` with exhaustive `prod|mock|test` parsing and a release assertion that rejects mock/test. Add `scripts/ci/validate_mobile_config.dart` to compare bundle IDs, project/app IDs, URL schemes and package IDs while redacting values. Keep Sentry/provider server secrets out of client config. `main.dart` must surface a blocking retry screen on Firebase initialization failure; it must never route to `TabPage` or Mock in production.
  Parallelization: Wave 1 | Blocked by: 1 | Blocks: 3,8,31-34 | Can parallelize with: 4,5.
  References: `.gitignore:48-50`; `lib/firebase_options.dart:1-48`; `lib/core/constants.dart:1-9`; `lib/main.dart:20-78`; `lib/ui/auth/auth_gate.dart:25-49`; `android/app/build.gradle:24-54`; `ios/Runner/Info.plist:11-49`.
  Acceptance criteria: this is an existing-correct boundary at checkpoint HEAD `b1b9398`, so capture mutation RED in a disposable Todo 2 export: temporarily make `AppEnvironment.requireSupportedBuild` accept `mock` release and make production `AuthGate` return `TabPage` when Firebase initialization is false; `flutter test --no-pub test/core/app_environment_test.dart test/auth/firebase_bootstrap_test.dart --reporter expanded` must fail the exact release-rejection and blocking-retry assertions. Revert only those disposable mutations, then the same tests, `dart run scripts/ci/validate_mobile_config.dart`, and a clean tracked-files-only clone targeted analysis are GREEN. Record repository-wide analyzer debt as the Wave 7 gate; Mock no-app runtime is closed by Todo 8.
  QA scenarios: happy: production config validation exits 0 with only redacted identifiers. Failure: in a temp clone change one bundle ID and remove one config file; validator must exit non-zero naming `bundle_id_mismatch` and `missing_config`, while app bootstrap fixture renders the blocking retry surface. Delete temp clone. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-2/`.
  Commit: N | draft `fix(bootstrap): make production configuration reproducible and fail closed`.

- [ ] 3. Repair CI quality/E2E wiring and require all release gates (C1-C6)
  What to do / Must NOT do: update and verify `.github/workflows/pr-check.yaml`, `.github/workflows/nightly-e2e.yaml`, `.github/workflows/build-staging.yaml`, and `.github/workflows/deploy-prod.yaml`; add the Flutter `integration_test` SDK dependency, pin the Patrol CLI/package versions and one exact invocation syntax, cache dependencies without caching generated secrets, and define separate PR, nightly-device and signed-artifact jobs. PR must run format, analyzer, unit/widget, Functions/Rules emulator and config validation; nightly must run Android+iOS Patrol; signed-release jobs only build/verify/retain artifacts by default. Move every Play upload, App Store/TestFlight upload and `shorebird release` action behind a protected manual `workflow_dispatch` input `publish=true` plus `environment: production`; absent both conditions, those steps must be unreachable. Do not suppress warnings, mark E2E optional, or publish from tags automatically.
  Parallelization: Wave 1 | Blocked by: 1,2,4,5 | Blocks: 31-34.
  References: `pubspec.yaml:38-79`; `integration_test/timer_flow_test.dart:1-50`; `docs/TESTING.md:1-38`; `.github/workflows/pr-check.yaml:1-40`; `.github/workflows/deploy-prod.yaml:1-80`; analyzer evidence (175 issues); format evidence (38/80 files).
  Acceptance criteria: RED: `flutter test integration_test/timer_flow_test.dart -d "$IOS_SIMULATOR_ID" --no-pub` fails specifically for missing `integration_test`. GREEN for wiring: `flutter pub get`; the timer integration test reaches device build/test discovery rather than dependency failure; `dart run scripts/ci/verify_workflow_contract.dart` parses every workflow and proves required commands/dependencies, pinned Patrol toolchain, no `continue-on-error`, no analyzer suppression/debug signer, no tag-triggered publishing, and the two-key `publish=true` + protected-environment gate around every external upload/`shorebird release`. Run current format/analyzer/test commands and store their expected baseline status; Todo 31 is the sole gate that requires every downstream product suite to be green after implementation.
  QA scenarios: happy: workflow-contract test enumerates PR/nightly/signed-artifact jobs, exact prerequisite edges, and proves a tag/default manual run has `externalUploads==0`. Failure: in a temp copy remove `integration_test`, omit emulator job, substitute debug signer, and add an unconditional Play/Shorebird action; validator names all four defects. Remove temp copy; no emulator needs to remain running. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-3/`.
  Commit: N | draft `ci(release): enforce analysis emulator e2e and signing gates`.

- [ ] 4. Configure Android upload signing and verify the AAB identity (C1)
  What to do / Must NOT do: add `config/release-signing.schema.json` and `scripts/ci/materialize_signing.dart`. Android contract requires `MOLDO_ANDROID_KEYSTORE_B64`, `MOLDO_ANDROID_KEYSTORE_PASSWORD`, `MOLDO_ANDROID_KEY_ALIAS`, `MOLDO_ANDROID_KEY_PASSWORD`, `MOLDO_ANDROID_CERT_SHA256`, and `MOLDO_ANDROID_APPLICATION_ID`. Materializer writes keystore/password files only under a mode-0700 temp directory and exports `MOLDO_ANDROID_KEYSTORE_PATH`; Gradle reads env and must fail release when any value is absent. Replace `signingConfigs.debug`; preserve debug signing only for debug. Never print secrets or commit generated files.
  Parallelization: Wave 1 | Blocked by: 1 | Blocks: 3,32 | Can parallelize with: 2,5.
  References: `android/app/build.gradle:1-68`; `docs/DEPLOYMENT.md:24-41`; observed AAB certificate `CN=Android Debug` (value not copied to plan).
  Acceptance criteria: define `TMP="$(mktemp -d)"`, `SIGNING_TMP="$TMP/signing"`, `ANDROID_AAB="$PWD/build/app/outputs/bundle/release/app-release.aab"`, `ANDROID_APKS="$TMP/moldo-release.apks"`, `ANDROID_UNIVERSAL_DIR="$TMP/android-universal"`, and `ANDROID_UNIVERSAL_APK="$ANDROID_UNIVERSAL_DIR/universal.apk"`; preflight also requires readable `BUNDLETOOL_JAR`, `ANDROID_SDK_ROOT`, exact `ANDROID_BUILD_TOOLS_VERSION`, and connected `ANDROID_DEVICE_ID`. Mutation RED: `env -u MOLDO_ANDROID_KEYSTORE_B64 flutter build appbundle --release --no-pub` exits non-zero `missing release signing configuration`; the captured baseline debug AAB fails `dart run scripts/ci/verify_android_artifact.dart --aab "$ANDROID_AAB" --expected-sha256 "$MOLDO_ANDROID_CERT_SHA256"`. GREEN after `dart run scripts/ci/materialize_signing.dart android --schema config/release-signing.schema.json --output "$SIGNING_TMP"`: `flutter build appbundle --release --no-pub --dart-define=SOURCE_DIGEST="$SOURCE_DIGEST"`; `keytool -printcert -jarfile "$ANDROID_AAB"`; `jarsigner -verify -verbose -certs "$ANDROID_AAB"`; and `dart run scripts/ci/verify_android_artifact.dart --aab "$ANDROID_AAB" --expected-sha256 "$MOLDO_ANDROID_CERT_SHA256"` all exit 0; SHA-256 equals env and differs from captured debug digest.
  QA scenarios: happy: `java -jar "$BUNDLETOOL_JAR" build-apks --bundle "$ANDROID_AAB" --output "$ANDROID_APKS" --mode universal --ks "$MOLDO_ANDROID_KEYSTORE_PATH" --ks-key-alias "$MOLDO_ANDROID_KEY_ALIAS" --ks-pass "file:$SIGNING_TMP/ks.pass" --key-pass "file:$SIGNING_TMP/key.pass"`; `mkdir -p "$ANDROID_UNIVERSAL_DIR"`; `unzip -j "$ANDROID_APKS" universal.apk -d "$ANDROID_UNIVERSAL_DIR"`; `adb -s "$ANDROID_DEVICE_ID" install -r "$ANDROID_UNIVERSAL_APK"`; `ANDROID_INSTALLED_PATH="$(adb -s "$ANDROID_DEVICE_ID" shell pm path "$MOLDO_ANDROID_APPLICATION_ID" | sed -n 's/^package://p' | head -n 1)"`; `adb -s "$ANDROID_DEVICE_ID" pull "$ANDROID_INSTALLED_PATH" "$TMP/installed-base.apk"`; `"$ANDROID_SDK_ROOT/build-tools/$ANDROID_BUILD_TOOLS_VERSION/apksigner" verify --print-certs "$TMP/installed-base.apk"`; validator compares the printed SHA-256 to env. Failure: debug/wrong digest/missing env each exits non-zero before install. Uninstall only QA package and securely delete `$SIGNING_TMP`, pulled APK and `.apks`; record absence. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-4/`.
  Commit: N | draft `build(android): require production upload signing`.

- [ ] 5. Complete iOS capabilities, TimerWidget target and reproducible signed archive configuration (C1, C3)
  What to do / Must NOT do: extend the checked signing schema/materializer with `MOLDO_IOS_TEAM_ID`, `MOLDO_IOS_APP_BUNDLE_ID`, `MOLDO_IOS_WIDGET_BUNDLE_ID`, `MOLDO_IOS_DISTRIBUTION_P12_B64`, `MOLDO_IOS_DISTRIBUTION_P12_PASSWORD`, `MOLDO_IOS_APPSTORE_PROFILE_B64`, `MOLDO_IOS_WIDGET_APPSTORE_PROFILE_B64`, `MOLDO_IOS_DEVELOPMENT_P12_B64`, `MOLDO_IOS_DEVELOPMENT_P12_PASSWORD`, `MOLDO_IOS_DEVELOPMENT_PROFILE_B64`, and `MOLDO_IOS_WIDGET_DEVELOPMENT_PROFILE_B64`. Materializer creates a temporary keychain, installs distinct Runner/TimerWidget profiles, and writes exact `ExportOptions.app-store-connect.plist` plus `ExportOptions.development.plist` mappings for both bundle IDs. Add Runner Apple Sign-In/app-group entitlements and real TimerWidget extension target with separate bundle ID/shared app group. Remove iOS plaintext provider secret keys. No upload.
  Parallelization: Wave 1 | Blocked by: 1,4 | Blocks: 3,32 | Can parallelize with: 2.
  References: `ios/Runner/Info.plist:29-89`; `ios/TimerWidget/TimerWidget.swift:1-80`; `ios/TimerWidget/TimerWidgetBundle.swift:1-30`; `ios/Runner.xcodeproj/project.pbxproj`; `lib/core/live_activity_manager.dart:1-55`; plaintext credential finding (exact value redacted).
  Acceptance criteria: archive construction requires every signing/profile variable above but does not require a device; device installation QA separately preflights `IOS_DEVICE_ID` and becomes `BLOCKED(owner prerequisite)` when unavailable. Mutation RED: `dart run scripts/ci/verify_ios_capabilities.dart --app build/ios/iphoneos/Runner.app` fails when Apple Sign-In/app group/TimerWidget `.appex` or either widget profile mapping is absent. GREEN after materialization/build: both app-store-connect and development IPA validators prove Runner and TimerWidget carry the correct distinct profiles, common TeamIdentifier/app group, expected entitlements/export method and exactly one `.appex`; `codesign --verify --deep --strict` exits 0; source contains no provider secret; bundle IDs are distinct/correct.
  QA scenarios: happy: `mkdir -p "$IOS_DEVELOPMENT_EXTRACT"`; `ditto -x -k "$IOS_DEVELOPMENT_IPA" "$IOS_DEVELOPMENT_EXTRACT"`; `xcrun devicectl device install app --device "$IOS_DEVICE_ID" "$IOS_DEVELOPMENT_EXTRACT/Payload/Runner.app"`; launch QA bundle, start a 1-minute session and observe one Live Activity start/update/end. Separately validate app-store-connect IPA without installing/uploading. Failure: temp copy without app-group/appex or wrong profile fails validator before export/install. Terminate app/Live Activity, uninstall only QA bundle, securely remove temp keychain/profiles/extractions. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-5/`.
  Commit: N | draft `build(ios): add auth and live-activity release capabilities`.

### Wave 2 — Trust boundary and contract freeze

- [ ] 6. Freeze typed authenticated command, identity and idempotency contracts (C2-C5)
  What to do / Must NOT do: create `docs/contracts/release_commands.md`, Zod schemas in `functions/src/contracts/`, and equivalent sealed/typed Dart DTOs in `lib/data/contracts/`. Define `verifySocialToken`, group commands, `startTimerSession`, ordered `recordTimerTransition` variants (`focusStart|pause|resume|focusDeadline|breakStart|breakDeadline|finish|abort` with sequence, command ID and client-observed UTC), `completeTimerSession`, `startGameRun`, `completeGameRun`, `resetRaid`, account deletion and queries. Server derives UID, group date/timezone, role and bounded server timestamps. Every mutation carries `commandId`; timer/game carry immutable `sessionId`/`runId`; raid carries server `raidId`. Specify legal states, sequence/replay, maximum clock skew/event delay, offline history-only/no-credit response, input bounds, typed error/result codes, transaction documents and lost-response retry. Never use client duration totals, nickname, boss name or displayed score as authority.
  Parallelization: Wave 2 | Blocked by: 1,2 | Blocks: 7-25.
  References: `lib/data/service/social_service.dart:22-70,230-354,358-654`; `lib/data/model/moldo_group.dart:13-121`; `lib/ui/timer/timer_view_model.dart:510-683`; `lib/game/game_engine.dart:1-410`; architecture principles in `AGENTS.md`.
  Acceptance criteria: RED contract tests `functions/test/contracts.test.ts` and `test/data/contracts/command_contract_test.dart` fail on missing schemas. GREEN commands `cd functions && npm test -- contracts.test.ts && npm run typecheck` and `flutter test --no-pub test/data/contracts/command_contract_test.dart --reporter expanded` both exit 0. `dart run scripts/qa/compare_contract_fixtures.dart` exits 0 only when canonical normalized JSON is byte-identical across Dart/TypeScript and every invalid fixture returns its documented typed error.
  QA scenarios: happy: parse and round-trip one valid fixture per command in both runtimes, compare normalized JSON byte-for-byte. Failure: fuzz boundary fixtures and assert exhaustive typed errors, no `any`, dynamic map casts or fallback UID. Cleanup removes generated fuzz/temp JSON. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-6/`.
  Commit: N | draft `feat(contracts): freeze authenticated idempotent command schemas`.

- [ ] 7. Add Firebase Functions, Emulator Suite and protected data model foundation (C1, C2, C4, C5)
  What to do / Must NOT do: scaffold `functions/` in TypeScript with strict Zod parsing, Firebase Admin, typed errors and structured logs; add `firestore.rules`, `firestore.indexes.json`, `firebase.json` emulator/functions entries and `test/integration/backend_authority_test.dart`. Collections: `users`, `groups`, `groups/{groupId}/attendance`, `groups/{groupId}/raids`, `groups/{groupId}/guestbook`, `commandLedger`, `timerSessions`, `gameRuns`. Protected collections deny client writes; callable Functions/Admin perform mutations. Do not weaken Rules to make client code pass and do not log provider tokens, secrets or PII.
  Parallelization: Wave 2 | Blocked by: 6 | Blocks: 8-25,31.
  References: `firebase.json`; absent rules/index findings; `lib/data/service/social_service.dart:74-658`; contract from Todo 6; `pubspec.yaml` Firebase dependencies.
  Acceptance criteria: RED `firebase emulators:exec --only auth,firestore "flutter test --no-pub test/integration/backend_authority_test.dart --plain-name 'direct protected write denied'"` fails while rules are absent. GREEN Functions lint/typecheck/test and full emulator Flutter command both exit 0; `jq -e '.deniedDirectWrites>=6 and .ledgerRows==1 and .missingIndexes==0' task-7/authority-report.json` is the binary oracle.
  QA scenarios: happy: authenticated emulator user executes a permitted read and one idempotent test command. Failure: forged UID, role, value, command replay and direct Firestore mutation are denied while stored state remains byte-equivalent. `firebase emulators:exec` owns shutdown; verify ports 4000/8080/9099/5001 are free. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-7/`.
  Commit: N | draft `feat(backend): add functions rules and emulator authority boundary`.

- [ ] 8. Make startup fail closed and Mock mode fully dependency-injected (C2)
  What to do / Must NOT do: introduce `AppBootstrapState` (`initializing|ready|authRequired|fatalConfig|retryableNetwork`) and inject Auth, Analytics, Social, Timer persistence and profile services through Provider/get_it per architecture rules. Production Firebase failure renders an error/retry surface and never `TabPage`. Mock/test builds register fake singleton services and must contain no call to `FirebaseAuth.instance`, `FirebaseAnalytics.instance`, `FirebasePerformance.instance` or FirebaseSocialService. Keep ViewModels thin; do not add scattered `if (isMockMode)` branches.
  Parallelization: Wave 2 | Blocked by: 2,6,7 | Blocks: 9,10,20,27,31-34 | Can parallelize with: 11-14 after 7.
  References: `lib/main.dart:20-78`; `lib/core/constants.dart:1-9`; `lib/core/analytics_service.dart:6-30`; `lib/ui/auth/auth_gate.dart:25-49`; `lib/di/service_locator.dart:1-18`; `lib/ui/settings/game_zone_screen.dart:125-129`; observed Mock Red Screen stack.
  Acceptance criteria: RED `flutter test --no-pub test/auth/bootstrap_fail_closed_test.dart --reporter expanded` reproduces prod init failure entering app and mock `[core/no-app]`. GREEN same test exits 0; Android/iOS mock smoke driver emits JSON and `jq -e '.tabsVisited==4 and .firebaseExceptions==0'` passes; prod-failure driver emits `jq -e '.retryVisible and .appBodySemantics==0 and .mockWrites==0'`. Static singleton-boundary test exits 0.
  QA scenarios: happy: mock cold start, switch all tabs, start/stop a 1-minute fake timer, open groups/game zone; console has no Firebase error. Failure: production config/auth service throws at initialization; only blocking error/retry appears and no local_test_user/mock data is created. Quit both runs and terminate QA apps. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-8/`.
  Commit: N | draft `fix(auth): fail closed and isolate mock dependencies`.

- [ ] 9. Replace spoofable social login with verified provider-to-Firebase identity (C2)
  What to do / Must NOT do: keep native Google Firebase credential flow; add cryptographic nonce/state to Apple; use Kakao short-lived provider token verification server-side; replace Naver's embedded client-secret SDK path with server-initiated OAuth Authorization Code + PKCE/state and an HTTPS app/universal-link callback, then map `(provider, providerSubject)` to one Firebase UID and return a Firebase custom token. Remove deterministic virtual email/password, fallback IDs, Android Naver secret metadata/resources and iOS plaintext Naver secret keys. User revokes/rotates the exposed Naver credential in the provider console before GREEN. Default Google web client ID must come from validated config. Redact tokens from Sentry/logs. Provider cancel is not an error; invalid/expired token fails without account creation.
  Parallelization: Wave 2 | Blocked by: 8 | Blocks: 10,27,33.
  References: `lib/ui/auth/auth_gate.dart:93-230,233-307`; `lib/ui/auth/auth_gate.dart:258-280` Apple null nonce; Todo 6 `verifySocialToken`; Todo 7 Functions foundation.
  Acceptance criteria: RED `test/auth/provider_identity_test.dart` proves deterministic credential creation/fallback IDs; Functions test proves unverified subject acceptance. GREEN: Flutter adapter tests plus `functions/test/auth/verify-social-token.test.ts` cover Google, Apple nonce, Kakao, Naver PKCE/state callback, cancellation, invalid/expired token and network failure. Emulator first login/restart/relogin returns the same Firebase UID for each provider; no virtual password or Naver client-secret value/key exists in tracked source, `git grep` or built artifacts; wrong Google client ID fails config validation before UI. Evidence includes a redacted user receipt that the previously exposed Naver credential was revoked/rotated, never its value.
  QA scenarios: happy: provider-stub emulator returns valid Kakao/Naver subject and custom-token login creates one UID reused on restart. Failure: forged subject, expired token, mismatched Apple nonce and empty Naver ID all return typed auth errors, create zero Firebase users and expose no token in logs. Stop stub/emulators and remove test accounts. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-9/`.
  Commit: N | draft `fix(auth): verify social identities before Firebase sign-in`.

- [ ] 10. Correct session restoration, biometrics, account switching, logout and deletion (C2)
  What to do / Must NOT do: use `idTokenChanges`/`userChanges` plus `reload()` before ready; model disabled/deleted/expired states. Bind every Hive box and active timer to current UID through a `UserDataSession` that closes prior boxes before opening new ones. Biometrics only unlocks a still-valid persisted Firebase session. Logout revokes provider session where supported, cancels timer/notifications, closes UID boxes and clears biometric metadata. Implement typed deletion states `idle→reauthRequired→providerRevoking→serverCascading→dataVerified→authDeleting→clientCleanup→deleted|retryableFailure`. After recent reauth/provider revoke, server command cascades and read-backs user-owned data, writes an Admin-only deletion receipt/tombstone keyed by command ID, then deletes Firebase Auth last through Admin. Client persists pending command before call; if response is lost and auth becomes invalid, next startup treats missing user + pending command as deletion success and performs local cleanup; independent Admin/emulator verifier reads the receipt. Failures before Auth deletion remain retryable/signed-in; no authenticated client read-back after Auth deletion.
  Parallelization: Wave 2 | Blocked by: 8,9 | Blocks: 11,12,14,19,20,27,31-34.
  References: `lib/main.dart:18,51-69`; `lib/ui/auth/auth_gate.dart:112-178,310-398`; `lib/ui/settings/settings_view_model.dart:35-104`; `lib/ui/settings/settings_screen.dart:449-480`; `lib/ui/timer/timer_screen.dart:200-245`; `lib/ui/my_page/my_page_screen.dart:57-78`.
  Acceptance criteria: RED `flutter test --no-pub test/auth/account_lifecycle_test.dart --plain-name 'deletion response loss' --reporter expanded` demonstrates swallowed error/ambiguous success. GREEN tests cover every typed state plus no/expired/disabled cached user, same-provider UID continuity, biometric cancel/fail/success, A→B isolation, provider revoke failure, cascade failure before Auth deletion, response loss before/after Auth deletion, duplicate command and cold-start pending cleanup. Emulator Admin verifier asserts receipt, zero owned docs and zero Auth user; local verifier asserts no UID boxes/biometric metadata/notifications. UI success appears only at `deleted`.
  QA scenarios: happy: delete B through the full state machine with `firebase emulators:exec --only auth,firestore,functions "cd functions && npm test -- account-deletion.test.ts && cd .. && flutter test --no-pub test/auth/account_lifecycle_test.dart --plain-name 'delete B through state machine' --reporter expanded"`; then `dart run scripts/qa/verify_account_cleanup.dart --firebase-project "$FIREBASE_EMULATOR_PROJECT" --uid "$QA_USER_B_UID" --command-id "$DELETE_COMMAND_ID" --hive-root "$QA_HIVE_ROOT"` exits 0. Failure: Functions test-only fault hook `DELETE_FAIL_AFTER=dataVerified` (available only under emulator `FUNCTIONS_EMULATOR=true`) leaves B authenticated/retryable; `DELETE_DROP_RESPONSE_AFTER=authDeleting` invalidates auth and cold start completes cleanup using pending command. Production build validator rejects both sentinel hook names from deployed Functions bundle. Stop emulator, remove test users/boxes/notifications. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-10/`.
  Commit: N | draft `fix(account): isolate UID state and make logout deletion reliable`.

### Wave 3 — Group and backend integrity

- [ ] 11. Replace permanent attendance/pass arrays with server-dated attendance records (C4)
  What to do / Must NOT do: add group `timeZone` (IANA, default `Asia/Seoul`) and store one `groups/{groupId}/attendance/{yyyy-MM-dd_uid}` record with `status=onTime|late|excused`, server-derived local date/lateness, server timestamp and command ID. Functions calculate gems/penalty atomically and idempotently; UI streams today's records. Migrate legacy arrays once without awarding gems. Device clock, caller `isLate`, and local reward arithmetic are never authoritative.
  Parallelization: Wave 3 | Blocked by: 6,7,10 | Blocks: 15,29,31-34 | Can parallelize with: 12-14,16-19,21.
  References: `lib/data/model/moldo_group.dart:13-35,75-121`; `lib/core/utils/meet_day_helper.dart:1-15`; `lib/data/service/social_service.dart:358-420,502-527`; `lib/ui/social/social_feed_screen.dart:1371-1455`.
  Acceptance criteria: RED `test/social/attendance_engine_test.dart` and `functions/test/groups/attendance.test.ts` reproduce next-day lockout and duplicate local gems. GREEN covers timezone boundary, on-time, late, excused, non-meet day, duplicate command, two simultaneous check-ins, check-in/pass race and legacy migration. `firebase emulators:exec --only auth,firestore,functions "cd functions && npm test -- attendance.test.ts"` plus Flutter tests exit 0; one date+UID record and one economy ledger mutation exist.
  QA scenarios: happy: set emulator server time around Asia/Seoul midnight and check in on two valid dates; each date has one record/reward. Failure: send two concurrent commands and spoof client time/isLate; exactly one server-derived result persists and local Hive hydrates it without extra gems. Stop emulator and remove seeded docs. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-11/`.
  Commit: N | draft `fix(groups): make attendance dated and idempotent`.

- [ ] 12. Bind invite, membership, role and active-group state to one authoritative group (C4, C5)
  What to do / Must NOT do: replace global invite-code join with `joinGroup(groupId, inviteCode, commandId)` and server-enforced code, visibility, level, kick and capacity rules; generate collision-resistant codes server-side. Membership/role stream invalidates Hive `active_group_id` immediately on kick/leave/delete and clears all related rule keys. Group detail launches GameZone with explicit immutable `groupId`; GameZone refuses a stale/nonmember group. Creator transfer/leave/delete are transactional and cannot leave a group ownerless.
  Parallelization: Wave 3 | Blocked by: 6,7,10 | Blocks: 15,22,29,31-34 | Can parallelize with: 11,13,14.
  References: `lib/data/service/social_service.dart:167-226,424-565`; `lib/ui/social/social_feed_screen.dart:263-358,769-984,1211-1305,1791,2197-2205`; `lib/ui/settings/game_zone_screen.dart:125-170`.
  Acceptance criteria: RED `flutter test --no-pub test/social/membership_flow_test.dart --plain-name 'invite bound to viewed group' --reporter expanded` fails on current behavior. GREEN membership Flutter+Functions/emulator commands exit 0 across the full matrix; `jq -e '.wrongGroupJoins==0 and .staleActiveGroups==0 and .ownerlessGroups==0 and .deniedNonmemberCommands>0' task-12/membership-report.json`.
  QA scenarios: happy: join A with A code, set active, launch A game and observe A raid only. Failure: enter B code in A dialog and kick user from a second client during gameplay; join is rejected for A, active group clears, pending completion cannot damage either raid. Clean emulator clients/docs. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-12/`.
  Commit: N | draft `fix(groups): bind membership and games to explicit group identity`.

- [ ] 13. Make raid damage and member rewards one atomic idempotent settlement (C3-C5)
  What to do / Must NOT do: model `groups/{groupId}/raids/{raidId}` with immutable boss config/reward, HP and status; reset creates a new server UUID raid ID. `applyRaidContribution` accepts a validated timer session/game run reference, derives bounded damage, checks membership/raid state, writes contribution ledger and decrements HP in one transaction. Final hit creates one settlement and increments every eligible member via atomic increments/batched server transaction; retries return the stored result. Boss display name is never ledger identity and HP=0 cannot exist without a settlement status/retry path.
  Parallelization: Wave 3 | Blocked by: 6,7 | Blocks: 15,18,22,29,31-34 | Can parallelize with: 11,12,14.
  References: `lib/data/service/social_service.dart:230-354`; Firestore read-after-write transaction contract; `lib/ui/timer/timer_screen.dart:1152-1175`; `lib/ui/settings/game_zone_screen.dart:143-170`.
  Acceptance criteria: RED `cd functions && npm test -- raid-settlement.test.ts -t read-after-write` fails on current transaction order. GREEN emulator suite exits 0 across the full matrix; `jq -e '.settlements==1 and .duplicateRewards==0 and .negativeHp==0 and .retryableTerminal' task-13/raid-report.json`.
  QA scenarios: happy: two members hit a 10-HP raid concurrently and each receives exactly one configured reward. Failure: kill network after callable response timeout then replay same command; stored contribution/reward counts remain one. Stop emulator, remove raid fixtures. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-13/`.
  Commit: N | draft `fix(groups): settle raids atomically with immutable raid IDs`.

- [ ] 14. Normalize feed/member queries, pagination, reporting and error states (C4, C6)
  What to do / Must NOT do: move guestbook entries/reports to subcollections with cursor pagination, server moderation thresholds and one report per reporter; delete recursive subcollections on group deletion via server function. Query all member UID chunks, not `chunks.first`, and paginate group/rank lists. Replace stream error-as-empty behavior with typed loading/empty/error/retry states. Retain `focusSchedules` as a supported group feature: validate/store IANA timezone plus schedules server-side, expose them in group settings, and schedule/cancel deterministic local reminders through the Todo 17 notification contract. No dead schedule fields.
  Parallelization: Wave 3/4 bridge | Blocked by: 6,7,10,17 | Blocks: 15,29,31-34 | Can parallelize with: 18,19.
  References: `lib/data/service/social_service.dart:139-166,215-226,474-542`; `lib/data/model/moldo_group.dart:13-35`; `lib/ui/social/social_feed_screen.dart:164-205,975-980,1262-1279,1855-2055`; `lib/ui/social/widget/group_form/focus_schedule_list.dart`.
  Acceptance criteria: RED `flutter test --no-pub test/social/social_query_state_test.dart --plain-name 'returns member eleven' --reporter expanded` fails. GREEN Flutter+emulator query suite exits 0 for all cases; `jq -e '.members==25 and .pages==3 and .duplicateReports==0 and .orphanDocs==0 and .falseEmpty==0' task-14/query-report.json`.
  QA scenarios: happy: 25-member group renders all states/rankings across pages and posts/reloads a guestbook entry. Failure: inject permission-denied and malformed member doc; error surface names retry, no “empty” false success, and one bad record is quarantined without crashing the stream. Remove fixtures/emulator. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-14/`.
  Commit: N | draft `fix(groups): normalize feeds queries and explicit error states`.

- [ ] 15. Lock group Rules and concurrency/replay invariants end to end (C2, C4, C5)
  What to do / Must NOT do: integrate Todos 11-14 into a complete Rules/Functions adversarial suite. Protected documents accept Admin-only mutations; authenticated reads respect membership/public visibility; command handlers re-read roles inside transactions. Add invariant-check helper that scans emulator state for orphaned creator, duplicate attendance, duplicate raid reward, negative gems/HP, stale active membership and unbounded embedded arrays. Do not grant broad wildcard writes.
  Parallelization: Wave 3 integration | Blocked by: 11-14 | Blocks: 20,29,31-34.
  References: `firestore.rules` and Functions modules from Todos 7,11-14; threat findings in `.omo/drafts/moldo-release-readiness-audit.md`; all `FirebaseSocialService` write methods `lib/data/service/social_service.dart:167-654`.
  Acceptance criteria: RED: temporarily load `test/fixtures/rules/permissive.rules`, then `firebase emulators:exec --only auth,firestore,functions "cd functions && npm test -- groups-adversarial.test.ts -t direct-protected-write"` must fail because the forbidden write succeeds; restore real rules before GREEN. GREEN full Functions+Dart command exits 0 and matrix includes unauthenticated, foreign UID, normal member acting creator, stale creator, kicked member, wrong invite, invalid values, 20 parallel check-ins, pass race, two final hits, timeout/replay, delete/leave/kick races and 25-member query. `jq -e '.violations == 0 and .commandsTested >= 20' invariant-report.json` is the binary oracle.
  QA scenarios: happy: `firebase emulators:exec --only auth,firestore,functions "cd functions && npm test -- groups-adversarial.test.ts && cd .. && flutter test --no-pub test/integration/group_concurrency_test.dart --reporter expanded"`, then parse invariant report. Failure: exact permissive-rules RED plus replay captured commands after role change; assertions require one result or permission error and unchanged state hash. Emulator command owns shutdown; `lsof` confirms 4000/8080/9099/5001 free and Admin cleanup verifier reports zero fixture docs. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-15/`.
  Commit: N | draft `test(groups): enforce rules concurrency and replay invariants`.

### Wave 4 — Timer correctness

- [ ] 16. Replace alternating-list timing with a pure versioned timer state machine and snapshot (C3)
  What to do / Must NOT do: extend `lib/timer/` with immutable `TimerSessionState`, exhaustive `TimerPhase`, typed `FocusSegment`/`BreakSegment`, and pure commands `start|pause|resume|interrupt|phaseDeadlineReached|reconcile(now)|finish|abort`. Store versioned snapshot fields: UID, session ID, config, phase, selected break duration, UTC phase start/deadline, accumulated segments, pause instant and last command sequence. Migrate or discard incompatible snapshots explicitly. `TimerViewModel` becomes a thin binder; remove even/odd list semantics and async initialization races. No `Timer.periodic` callback directly writes rewards/history.
  Parallelization: Wave 4 | Blocked by: 6,7,8,10 | Blocks: 17-20,28,31-34 | Can parallelize with: 11-14,21.
  References: `lib/timer/timer_engine.dart:1-128`; `lib/ui/timer/timer_view_model.dart:24-74,94-186,257-474,686-733,939-975`; `lib/data/model/session_config.dart`; architecture principle: pure Dart engine/thin ViewModel.
  Acceptance criteria: RED `test/timer/timer_session_engine_test.dart` reproduces pausedBreak→focus misclassification, background duplicate zero segment and load/start race. GREEN table tests cover every legal/illegal transition, exact boundary `now==deadline`, pause/resume, break-ready, completed/aborted, snapshot roundtrip/version migration, repeated command idempotency and nonnegative durations. `flutter test --no-pub test/timer/timer_session_engine_test.dart test/timer/timer_engine_test.dart --reporter expanded` exits 0; exhaustive switch has no default fallback.
  QA scenarios: happy: two full focus/break cycles plus pause/resume produce typed segments and exact totals. Failure: corrupt/old snapshot, out-of-order/repeated command and clock before previous instant return typed recovery/error without reward or crash. Remove temp Hive boxes. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-16/`.
  Commit: N | draft `refactor(timer): introduce pure persisted session state machine`.

- [ ] 17. Define and implement background, cold-start and notification timeline semantics (C3)
  What to do / Must NOT do: persist the chosen break duration before focus begins. Foreground may auto-chain focus→break→next focus. On pause/background, each active timer session owns a namespaced pair of exactly two timer alarms: `timer:{sessionId}:focus-end` and `timer:{sessionId}:break-end`; “exactly two” applies only to that active timer namespace. Group `focusSchedules` use a separate `group:{groupId}:schedule:{scheduleId}` namespace, one pending reminder per enabled future occurrence inside the documented rolling window, deduplicated by schedule occurrence. Editing/disabling a schedule or leaving/kick/delete/logout cancels its group namespace without touching the timer pair. If app remains suspended past break end, reconcile focus+break but stop at `awaitingFocusConfirmation`; never begin another focus invisibly. Cold start/OS kill reads snapshot and reconciles wall clock; abort/delete/logout cancels session alarms and Live Activity. Handle permission denied, exact-alarm unavailable, time-zone/clock change and app lifecycle states without double counting.
  Parallelization: Wave 4 | Blocked by: 16 | Blocks: 20,28,31-34 | Can parallelize with: 18,19.
  References: `lib/ui/timer/timer_view_model.dart:249-254,367-474,760-920`; `lib/core/notification_manager.dart:1-280`; `lib/core/live_activity_manager.dart:1-55`; Android manifest alarm permissions; iOS Info.plist Live Activity key.
  Acceptance criteria: RED `flutter test --no-pub test/timer/timer_background_recovery_test.dart --plain-name 'background equals foreground policy' --reporter expanded` fails. GREEN full fake-clock suite exits 0 for every boundary and proves `timerAlarmCount<=2`, unique group occurrence keys, timer/group namespace isolation, timezone/DST rescheduling, and cancellation on schedule edit/disable/leave/kick/delete/logout; `jq -e '.duplicateNotifications==0 and .phantomNotifications==0 and .totalMismatches==0 and .timerNamespaceLeaks==0 and .groupNamespaceLeaks==0' task-17/background-report.json`.
  QA scenarios: happy: on real Android+iOS QA devices start 1-minute focus/1-minute break, background through both, observe two alarms, reopen into `awaitingFocusConfirmation` with exact totals and zero extra focus. Failure: deny notifications/exact alarm, kill app, relaunch; session reconciles in-app with explicit degraded-alert state and no crash/phantom alarm. Terminate apps and cancel all QA notification IDs/Live Activity. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-17/`.
  Commit: N | draft `fix(timer): reconcile background timeline and notifications deterministically`.

- [ ] 18. Make timer completion, rewards and raid contribution server-authoritative and exactly once (C3, C4)
  What to do / Must NOT do: implement `startTimerSession`, idempotent `recordTimerTransition`, and `completeTimerSession` Functions from Todo 6. Server start receipt anchors sequence/time; each online transition is authenticated, monotonic and bounded by server receipt/deadlines. Server replays accepted transitions and derives credited focus; client totals are ignored. Client outbox persists every transition before send. Offline entries can restore local history, but if order/time cannot be proven or pause/resume was not acknowledged within the documented bound, completion returns `historyOnlyNoCredit` with zero EXP/gems/quest/streak/daily-goal/raid effects. Valid ≥60-second replay settles economy/raid atomically; duplicate/lost response returns stored result.
  Parallelization: Wave 4 | Blocked by: 6,7,13,16 | Blocks: 19,20,28,31-34 | Can parallelize with: 17.
  References: `lib/ui/timer/timer_view_model.dart:492-683`; `lib/timer/timer_engine.dart:96-128`; `lib/ui/timer/timer_screen.dart:1152-1175`; Todo 13 raid contract; existing RewardCalculator tests.
  Acceptance criteria: RED `firebase emulators:exec --only auth,firestore,functions "cd functions && npm test -- complete-session.test.ts -t client-total-forgery"` proves current client total can reward. GREEN Functions/Flutter/emulator tests cover 0/59/60/61 replay-derived seconds, online pause/resume, offline continuous interval, offline unacknowledged pause, reordered/duplicate/forged timestamps, clock skew, lost response, two devices same session, daily goal once, quest/streak order and raid states. Valid replay creates one result/reward/contribution; unverifiable offline returns `historyOnlyNoCredit` and only local history.
  QA scenarios: happy: start online, record ordered focusStart/deadline/finish, lose completion response, replay and receive identical credited result once. Failure: queue offline pause/resume with forged totals and reordered sequence; exact emulator command plus `flutter test --no-pub test/timer/timer_completion_outbox_test.dart --plain-name 'unverifiable offline is history only' --reporter expanded` returns no-credit and zero economy/raid. Fault adapters live only under `functions/test/support` and `test/support`; `dart run scripts/ci/verify_production_bundle.dart` fails if their sentinels appear in production Functions/app artifacts. Stop emulator and clear test outbox/users. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-18/`.
  Commit: N | draft `fix(timer): settle sessions and rewards exactly once on server`.

- [ ] 19. Normalize history, goals, streaks and multi-device hydration (C2, C3)
  What to do / Must NOT do: replace global `late final datas` and local-max migration with UID-scoped repository lifecycle. Server session results are source of truth; Hive is a versioned cache/outbox. Fix same-day history merge and weighted focus score using immutable sessions rather than read-modify-write totals. Hydrate goals, streak, EXP/gems, quests and weekly routine after auth; resolve cache/server versions deterministically, never overwrite newer server values with zero/new-device cache. Await every Hive write and surface quarantine/recovery for malformed values.
  Parallelization: Wave 4 | Blocked by: 10,16,18 | Blocks: 20,28,31-34 | Can parallelize with: 17.
  References: `lib/main.dart:18,51-69`; `lib/ui/timer/timer_view_model.dart:188-247,527-683,693-710,927-975`; `lib/data/model/study_data.dart`; `lib/ui/my_page/my_page_screen.dart:57-78`; `lib/ui/my_page/my_page_view_model.dart`.
  Acceptance criteria: RED `test/timer/timer_history_repository_test.dart` reproduces weighted-score double count, unawaited write and new-device zero overwrite. GREEN covers same-day multiple sessions, midnight/timezone, two devices, stale cache, malformed bool/int/map/date, server unavailable, migration once and account switch. `flutter test --no-pub test/timer/timer_history_repository_test.dart test/auth/account_lifecycle_test.dart --reporter expanded` and emulator hydration test exit 0.
  QA scenarios: happy: device A creates two sessions, device B cold starts and receives identical history/economy; A/B add concurrent sessions and converge. Failure: corrupt Hive/cache version and interrupt write; app quarantines cache, rehydrates server and never lowers server totals. Delete temp boxes/emulator docs. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-19/`.
  Commit: N | draft `fix(timer): use UID-scoped server history with resilient cache`.

- [ ] 20. Rebuild timer UI flow and device E2E against the state-machine contract (C3, C6)
  What to do / Must NOT do: bind `TimerScreen` to the pure engine/repository without duplicate defaults or dormant contradictory setup dialogs. Make setup/start/pause/resume/interrupt/break-ready/break/prompt/finish/reward states accessible and deterministic. Replace current invalid E2E step (`세션 완료` immediately after start) with test hooks/fake clock that advance phases through production code. Group completion calls only the server session command; UI awaits typed result and displays success/error/retry correctly. Keep visuals/design tokens; no broad redesign.
  Parallelization: Wave 4 integration | Blocked by: 15-19 | Blocks: 28,31-34.
  References: `integration_test/timer_flow_test.dart:6-50`; `lib/ui/timer/timer_screen.dart:58-140,725-1028,1046-1309,1364-1910`; `lib/ui/input/study_time_input_screen.dart`; Todo 16 state contract.
  Acceptance criteria: RED `flutter test integration_test/timer_flow_test.dart -d "$IOS_SIMULATOR_ID" --no-pub --reporter expanded` fails at the current invalid `세션 완료` step. GREEN: `flutter test --no-pub test/timer/timer_screen_flow_test.dart --reporter expanded`; `patrol test -t integration_test/timer_flow_test.dart -d "$ANDROID_DEVICE_ID" --dart-define=ENV=test`; and `patrol test -t integration_test/timer_flow_test.dart -d "$IOS_DEVICE_ID" --dart-define=ENV=test` all exit 0; `jq -e '.states==29 and .failedActions==0 and .duplicateResults==0' task-20/timer-flow-report.json`.
  QA scenarios: happy: setup→start→pause→resume→focus end→break→confirm next focus→goal complete→server reward→idle, then cold restart showing saved history. Failure: network loss at finish, permission denial, group kick during session and OS kill at each phase; UI remains recoverable, no duplicate result/notification/damage. Save action transcript/screenshots; quit apps, reset only QA accounts/notifications. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-20/`.
  Commit: N | draft `fix(timer): bind complete UI flow to verified session engine`.

### Wave 5 — Four-game correctness

- [ ] 21. Add server-issued deterministic game runs and replay validation (C4, C5)
  What to do / Must NOT do: implement `startGameRun` returning authenticated `runId`, game ID, server seed/config, start/expiry timestamps and optional explicit group/raid identity. Client engines consume the seed and record typed, monotonic input events; `completeGameRun` replays each game's bounded rules server-side, derives accepted score/damage and writes one result/contribution ledger. Define max duration/event count/rate and legal event sequence per game. Client displayed score is informational and never trusted. Keep canonical cross-runtime JSON vectors so Dart and TypeScript replay exactly.
  Parallelization: Wave 5 | Blocked by: 6,7 | Blocks: 22-25,30,31-34 | Can parallelize with: 11-19.
  References: `lib/game/game_engine.dart:1-410`; `lib/ui/settings/game_zone_screen.dart:68-180`; Todo 6 `startGameRun`/`completeGameRun`; Todo 13 raid contribution.
  Acceptance criteria: RED `cd functions && npm test -- replay.test.ts -t forged-score` fails. GREEN Functions+Dart vector suites exit 0; `dart run scripts/qa/compare_game_vectors.dart` exits 0 and `jq -e '.games==4 and .vectorMismatches==0 and .acceptedForgeries==0 and .duplicateResults==0' task-21/replay-report.json`.
  QA scenarios: happy: start and complete one seeded run per game through emulator, compare client preview/server accepted score and optional raid contribution. Failure: edit score, seed, timestamps and group after play; server rejects with zero result/damage. Stop emulator and remove run fixtures. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-21/`.
  Commit: N | draft `feat(games): validate deterministic server-issued game runs`.

- [ ] 22. Fix GameZone discovery, explicit group routing and result persistence ordering (C4-C6)
  What to do / Must NOT do: every GameZone launch passes explicit nullable `groupId`; verify membership before requesting a group run; social boss CTA passes viewed group; timer break passes its active validated group. Remove stale Hive-only authority. Persist server-accepted result and local cache after completion acknowledgement; a network failure leaves an outbox/retry and never loses a personal best or damages the wrong raid. Include Card Match as the fourth game in every ranking tab, query, empty/loading/error fixture and server replay contract. Fix “게임 존” navigation callback wiring.
  Parallelization: Wave 5 | Blocked by: 12,13,21 | Blocks: 30,31-34 | Can parallelize with: 23-25.
  References: `lib/ui/settings/game_zone_screen.dart:18-180,271-430`; `lib/ui/social/social_feed_screen.dart:1791,2220-2285`; `lib/ui/tab_page.dart:48-76`; `lib/ui/timer/timer_screen.dart:1866-1895`.
  Acceptance criteria: RED `flutter test --no-pub test/game/game_zone_routing_test.dart --plain-name 'viewed group owns run' --reporter expanded` fails. GREEN full routing/emulator suite exits 0; `jq -e '.crossGroupDamage==0 and .lostPersonalBests==0 and .staleActiveGroups==0 and .rankingGames==4' task-22/routing-report.json`.
  QA scenarios: happy: active A, open B detail, complete B run and observe only B raid/ranking; personal best persists. Failure: kick user mid-run and drop response; retry returns permission/result policy without A/B cross-damage or lost local result. Clean emulator/outbox. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-22/`.
  Commit: N | draft `fix(games): bind results to explicit groups and durable outbox`.

- [ ] 23. Make Slasher and Stroop runs bounded, cancellable and resize-safe (C5, C6)
  What to do / Must NOT do: instantiate Flame games once in Stateful lifecycle, dispose timers/components, guard completion one-shot, reject input after terminal state, and reposition elements in `onGameResize`. Slasher uses server-issued seed/spawn schedule and bounded duration/events; Stroop generates exact intended same/different distribution from seed, handles timeout/input race once, and supplies non-color text/icon semantics for accessibility. UI instructions/HUD use flexible/wrapping layouts.
  Parallelization: Wave 5 | Blocked by: 21 | Blocks: 30,31-34 | Can parallelize with: 24,25.
  References: `lib/game/game_engine.dart:21-164`; `lib/ui/settings/game/distraction_slasher_game.dart:10-190`; `lib/ui/settings/game/stroop_matcher_game.dart:9-260`.
  Acceptance criteria: RED `flutter test --no-pub test/game/slasher_stroop_lifecycle_test.dart --plain-name 'terminal callback exactly once' --reporter expanded` fails. GREEN lifecycle/widget suites exit 0; `jq -e '.terminalCallbacks==2 and .duplicateCallbacks==0 and .activeLoopsAfterDispose==0 and .overflows==0' task-23/game-report.json`.
  QA scenarios: happy: complete seeded normal run for each game and server replay matches. Failure: simultaneous timeout/input, rotate/theme rebuild, background/resume, rapid multi-tap after game-over; one result only and no stale task. Dispose widgets and verify zero active timers/game loops. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-23/`.
  Commit: N | draft `fix(games): bound Slasher and Stroop lifecycle and scoring`.

- [ ] 24. Cancel stale Card Match continuations and make timing/restart exact (C5, C6)
  What to do / Must NOT do: move delayed comparisons into cancellable generation-tagged operations owned by the engine/controller; restart increments generation and cancels timer/delays before resetting indices. Timeout/final pair/comparison use one terminal transition and callback. Use monotonic wall-clock deadline so 60 seconds ends at 60, background time follows documented policy, and server seed fixes deck. Make grid/result action responsive/scrollable in landscape without hiding controls.
  Parallelization: Wave 5 | Blocked by: 21 | Blocks: 30,31-34 | Can parallelize with: 23,25.
  References: `lib/game/game_engine.dart:251-410`; `lib/ui/settings/game/card_match_game.dart:10-250`; `test/game/game_engine_test.dart:130-200` (currently pins 61-second behavior).
  Acceptance criteria: RED `flutter test --no-pub test/game/card_match_lifecycle_test.dart --plain-name 'restart cancels pending comparison' --reporter expanded` fails. GREEN fake-clock/widget suites exit 0; `jq -e '.exceptions==0 and .duplicateResults==0 and .durationSeconds==60 and .activeTimersAfterDispose==0 and .overflows==0' task-24/card-report.json`.
  QA scenarios: happy: complete all pairs at boundary and server replay accepts one result. Failure: at one second select mismatch, trigger timeout, immediately restart and dispose; no exception, old generation cannot mutate new deck or submit damage. Verify no timers after dispose. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-24/`.
  Commit: N | draft `fix(games): cancel stale Card Match work across restart and timeout`.

- [ ] 25. Enforce one Breathe score per cycle and safe delayed completion/accessibility (C5, C6)
  What to do / Must NOT do: server config defines cycle count/period and accepted timing windows; engine allows at most one scoring tap per unique cycle and records normalized offset. Ten rapid taps in one cycle cannot finish. Replace uncancellable `Future.delayed` with owned cancellable operation/generation guard; close/background/dispose cannot submit or pop twice. Resize positions dynamically and expose semantic inhale/hold/exhale instructions plus reduced-motion behavior.
  Parallelization: Wave 5 | Blocked by: 21 | Blocks: 30,31-34 | Can parallelize with: 23,24.
  References: `lib/game/game_engine.dart:166-230`; `lib/ui/settings/game/breathe_sync_game.dart:10-310`; UI risk at HUD row `:76` and delayed completion `:268`.
  Acceptance criteria: RED `flutter test --no-pub test/game/breathe_lifecycle_test.dart --plain-name 'one score per cycle' --reporter expanded` fails. GREEN fake-clock/replay/widget suites exit 0; `jq -e '.acceptedCycles==10 and .rapidDuplicateScores==0 and .duplicateResults==0 and .delayedCallbacksAfterDispose==0 and .overflows==0' task-25/breathe-report.json`.
  QA scenarios: happy: ten-cycle run records ten unique cycles and one accepted server result. Failure: 10 taps in first second then close at 1.4 seconds; run remains incomplete, no result/raid damage and navigation stack pops only requested screen. Cancel timers and confirm no delayed callback. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-25/`.
  Commit: N | draft `fix(games): make Breathe scoring cycle-bound and cancellable`.

### Wave 6 — Complete visual and interaction matrix

- [ ] 26. Create the deterministic 105-state fixture/golden manifest and overflow harness (C6)
  What to do / Must NOT do: add `test/ui/release_state_manifest.dart`, deterministic fake repositories/clocks, and `test/ui/release_matrix_test.dart`. Manifest count must be exactly 105 base states: Auth A01-A09 (unavailable/loading/Android login/iOS login/biometric/loading/error/enrol/native); Shell S01-S09 (splash, four tabs, active-timer switch, settings, inset, locale/theme); Timer T01-T29 (idle/setup/group/subject/focus/pause/break-ready/break/completed/interrupt/reset/score/reward/group-boss/daily-goal/therapy/timeline/dormant decisions); Groups G01-G30 (explore/filter/cards/my/join/create/time/detail/attendance/live/profile/boss/guestbook/rankings/settings/delete/leave/delegation/management/start/toast); Games Z01-Z09 (zone/cards/toast/share/four game state families/rotation/theme); My/Garden/Settings M01-M19 (loading/empty/data/analysis/roadmap/stamps/routines/timeline/goal/garden/quests/shop/locale/theme/biometric/notification/logout-delete). Each state has deterministic fixture and at least P0.
  Parallelization: Wave 6 | Blocked by: 8,10,15,20,22-25 | Blocks: 27-34.
  References: entry points `lib/ui/auth/auth_gate.dart:25`, `lib/ui/tab_page.dart:48`, `lib/ui/timer/timer_screen.dart:1539`, `lib/ui/social/social_feed_screen.dart:31`, `lib/ui/settings/game_zone_screen.dart:288`, `lib/ui/my_page/my_page_screen.dart:22`, `lib/ui/my_page/widget/focus_garden_widget.dart:326`, `lib/ui/settings/settings_screen.dart:13`; state details in the approved audit findings.
  Acceptance criteria: RED manifest test fails because states/harness/goldens are absent. GREEN: `flutter test --no-pub test/ui/release_matrix_test.dart --reporter expanded` asserts `manifest.length == 105`, unique IDs, every state has fixture/P0, every risk state has required profiles, `tester.takeException()==null`, no Flutter error contains `overflowed by`, required controls are inside safe bounds/scroll-reachable/hit-testable, critical labels do not exceed lines, touch targets ≥44×44, contrast thresholds and deterministic golden filenames. Normal CI may never pass `--update-goldens`.
  QA scenarios: happy: run all 105 at P0 and produce manifest JSON/checksums. Failure: temporary mutation sets timer dial width 400 and removes one state; tests must fail with exact state/profile/overflow and count 104. Revert mutation with apply_patch and remove temp captures. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-26/`.
  Commit: N | draft `test(ui): add deterministic 105-state release matrix`.

- [ ] 27. Verify auth and shell across locale, theme, compact, landscape and native provider states (C2, C6)
  What to do / Must NOT do: implement fixtures/goldens and responsive fixes for A01-A09/S01-S09. Add SafeArea/scroll/flexible behavior without changing visual identity. Profiles: P0 393×852 KO dark 1.0; P1 same EN light; P2 320×568 KO dark; P3 360×640 EN light 1.3; P4 412×915 KO light 2.0; P5 852×393 KO dark; P6 915×412 EN light 2.0; P7 280×653; P8 744×1133; P9 1133×744 1.3; P10 600×480; P11 393×852 text 1.3 + keyboard inset 336. Native Google/Apple/Kakao/Naver/biometric surfaces require fresh physical-device screenshots but no account mutation beyond QA accounts.
  Parallelization: Wave 6 | Blocked by: 26 | Blocks: 31-34 | Can parallelize with: 28-30.
  References: `lib/ui/auth/auth_gate.dart:400-746`; `lib/ui/tab_page.dart:48-80`; `lib/ui/widget/sega_bottom_nav.dart:20-90`; `lib/core/utils/responsive.dart:1-30`; missing logo fallback area `auth_gate.dart:537`.
  Acceptance criteria: RED `flutter test --no-pub test/ui/release_matrix_test.dart --plain-name 'A03 P5 login landscape' --reporter expanded` must fail before responsive fix with overflow/unsafe control assertion. GREEN auth/shell subset passes canonical Appendix A assignments, KO/EN/themes/provider states/tab persistence; `jq -e '.failed==0 and .states==18' task-27/qa-manifest.json`. VoiceOver/TalkBack semantics dump contains button roles/names in logical order.
  QA scenarios: happy: `patrol test -t integration_test/release_readiness_test.dart -d "$ANDROID_DEVICE_ID" --dart-define=ENV=test --dart-define=JOURNEY_TAG=auth-shell` and `patrol test -t integration_test/release_readiness_test.dart -d "$IOS_DEVICE_ID" --dart-define=ENV=test --dart-define=JOURNEY_TAG=auth-shell` run the tagged journey and write screenshots+JSON. Failure: bootstrap fixture throws, matrix runs A01/P6 and A08/P11; assertions require only blocking retry and reachable enrol actions. Native permission/provider cancellation uses `xcrun simctl privacy booted reset all "$MOLDO_IOS_APP_BUNDLE_ID"` and `adb -s "$ANDROID_DEVICE_ID" shell pm clear "$MOLDO_ANDROID_APPLICATION_ID"` on QA bundles; close sheets/apps/delete QA session. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-27/`.
  Commit: N | draft `fix(ui): harden auth and shell responsive states`.

- [ ] 28. Verify all 29 timer states at compact, large-text, landscape, tablet and keyboard profiles (C3, C6)
  What to do / Must NOT do: implement T01-T29 fixture/golden assignments and responsive fixes. Replace fixed 240px dial with bounded constraints; make score/setup/therapy/reward surfaces scroll-controlled; convert rigid preset rows to Wrap/scroll. T28 is the already-wired `TimerSettingPanel` setup state. Delete the unreachable `_showAchievementDialog` code and repurpose T29 as the Todo 17 `awaitingFocusConfirmation` + degraded-notification state; do not add a duplicate achievement modal. Preserve tokens/animations; capture roulette, breathing and press transitions at rest/~100ms/settled.
  Parallelization: Wave 6 | Blocked by: 20,26 | Blocks: 31-34 | Can parallelize with: 27,29,30.
  References: `lib/ui/timer/timer_screen.dart:939-1309,1539-1910`; fixed dial `:1684,1727`; `lib/ui/input/study_time_input_screen.dart:317,401`; `lib/ui/timer/widget/meditation_therapy_widget.dart`.
  Acceptance criteria: RED `flutter test --no-pub test/ui/release_matrix_test.dart --plain-name 'T01 P2 compact timer dial' --reporter expanded` fails on current fixed dial. GREEN all T01-T29 pass Appendix A profiles; T06/T07/T23 include P11; `jq -e '.failed==0 and .states==29 and .overflows==0' task-28/qa-manifest.json`; required controls bounds/hit tests and golden freshness timestamps exceed final source edit.
  QA scenarios: happy: `flutter test --no-pub test/ui/release_matrix_test.dart --plain-name 'timer states' --reporter expanded` captures every state/motion, then Todo 20's exact Android/iOS Patrol commands rotate/background a real 1-minute focus/break. Failure: run exact T01/P2, T18/P6, T23/P11 fixtures with long KO/EN strings; binary assertions require zero exception and action reachable. Deny notifications with `adb shell pm revoke "$MOLDO_ANDROID_APPLICATION_ID" android.permission.POST_NOTIFICATIONS` and `xcrun simctl privacy booted revoke notifications "$MOLDO_IOS_APP_BUNDLE_ID"`; restore, close contexts and cancel IDs/Live Activity. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-28/`.
  Commit: N | draft `fix(ui): make every timer state responsive and testable`.

- [ ] 29. Verify all 30 group/social states including long content, errors and role variants (C4, C6)
  What to do / Must NOT do: implement G01-G30 fixture/golden assignments and responsive fixes for long group names, creator transfer, fixed dialog/member grid/bottom bar, guestbook keyboard, rankings and errors. Dialog titles may wrap; bodies/actions scroll independently; live grid adapts columns/aspect; AppBar preserves actions and accessible full group name. Stream errors must be visually distinct from empty. Use max legal content and 25-member fixtures.
  Parallelization: Wave 6 | Blocked by: 15,26 | Blocks: 31-34 | Can parallelize with: 27,28,30.
  References: `lib/ui/social/social_feed_screen.dart:31-2660`; risk rows `:769-984,1286-1297,1881,2011-2149,2575`; `lib/ui/social/widget/group_create_dialog.dart`; `lib/ui/social/widget/mate_profile_dialog.dart:103`; `lib/ui/widget/sega_dialog.dart:76-93`.
  Acceptance criteria: RED `flutter test --no-pub test/ui/release_matrix_test.dart --plain-name 'G26 P6 creator transfer' --reporter expanded` fails current title/body constraints. GREEN G01-G30 pass Appendix A profiles, roles/errors/content; `jq -e '.failed==0 and .states==30 and .overflows==0 and .falseEmpty==0' task-29/qa-manifest.json`.
  QA scenarios: happy: emulator-seeded 25-member group journey runs with `patrol test -t integration_test/release_readiness_test.dart -d "$ANDROID_DEVICE_ID" --dart-define=ENV=test --dart-define=JOURNEY_TAG=groups` and `patrol test -t integration_test/release_readiness_test.dart -d "$IOS_DEVICE_ID" --dart-define=ENV=test --dart-define=JOURNEY_TAG=groups`, with group-tagged JSON/screenshots. Failure: Functions test support returns permission-denied/malformed member for G10/G14/G26 and matrix runs P4/P6/P11; typed retry exists, no empty-success/overflow. Admin cleanup removes seeded group/subcollections and `jq -e '.remainingDocs==0' cleanup-report.json`. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-29/`.
  Commit: N | draft `fix(ui): harden complete group and social state matrix`.

- [ ] 30. Verify all game, My Page, Garden and Settings states with accessibility and rotation (C5, C6)
  What to do / Must NOT do: implement Z01-Z09/M01-M19 fixtures/goldens and responsive fixes. Game cards/HUD/instructions/grid adapt to P2/P5/P6/P8; rotation during active play preserves run state. My Page stat/Goldilocks/timeline rows, Garden gem/shop/quest rows and Settings theme buttons use Flex/Wrap/constraints without hiding critical copy. Replace raw GestureDetector-only buttons with semantic/focus/keyboard-capable controls while preserving Sega styling. Hardcoded Korean game strings gain KO/EN keys; color games have non-color cues.
  Parallelization: Wave 6 | Blocked by: 22-26 | Blocks: 31-34 | Can parallelize with: 27-29.
  References: `lib/ui/settings/game_zone_screen.dart:288-430`; game screens; `lib/ui/my_page/my_page_screen.dart:266-684`; `lib/ui/my_page/widget/focus_garden_widget.dart:351-620`; `lib/ui/settings/settings_screen.dart:69-500`; `lib/ui/widget/sega_button.dart:150-230`.
  Acceptance criteria: RED `flutter test --no-pub test/ui/release_matrix_test.dart --plain-name 'Z07 P5 Card Match landscape' --reporter expanded` fails current grid/action geometry. GREEN Z01-Z09/M01-M19 pass Appendix A profiles; `jq -e '.failed==0 and .states==28 and .overflows==0 and .semanticFailures==0' task-30/qa-manifest.json`; semantics actions emit exactly one callback.
  QA scenarios: happy: seeded game/widget journeys plus account surfaces run with screenshot/semantics manifests. Failure: exact Z04/Z05/Z06/Z07 and M03/M04/M09/M14/M16 fixtures use 10-digit score/long names/P6/reduced motion/unsupported permission; binary manifest remains zero failures. Dispose test binding/game loops/dialogs, clear QA settings and assert timer registry count zero. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-30/`.
  Commit: N | draft `fix(ui): complete responsive accessible game and account surfaces`.

### Wave 7 — Signed release proof

- [ ] 31. Run full deterministic quality, coverage, emulator and visual gates (C1-C6)
  What to do / Must NOT do: reconcile all changed paths, remove warnings/format drift caused or exposed in release scope, export the exact Todo 1 baseline plus accepted patches, freeze its source manifest/digest receipt, run complete suites from that immutable export without skips, and generate one machine-readable gate summary linking every C1-C6 criterion to command/artifact. Raise meaningful coverage around new engines/contracts; do not chase percentage by tautological tests or exclude files. After the receipt is written, any source/plan/ledger edit invalidates Todo 31 and requires a fresh export and full gate rerun.
  Parallelization: Wave 7 | Blocked by: 3,7,15,20,22-30 | Blocks: 32,34,F1-F4 | Can parallelize with: none.
  References: all Todo evidence; `analysis_options.yaml`; `docs/TESTING.md`; `scripts/check_coverage.dart`; current baseline 49 tests/175 analyzer issues.
  Acceptance criteria: RED mutations remain as specified. GREEN begins with `dart run scripts/qa/source_snapshot.dart export --baseline .omo/evidence/moldo-release-readiness-audit/source-baseline-v5 --patch-index .omo/evidence/moldo-release-readiness-audit/accepted-patches.json --output .omo/evidence/moldo-release-readiness-audit/task-31/accepted-source`, then writes `source-receipt.json` containing canonical source root, manifest SHA-256, ownership SHA-256, ordered patch digests and checkpoint HEAD. Run every format/analyze/test/emulator/Patrol/gate command from that export; all exit 0. `jq -e '.allPassed and .stateCount==105 and .skipped==0 and .suppressionsAdded==0 and .sourceReceiptLocked' gate-summary.json` exits 0, and recomputing the source digest after all gates matches the receipt byte-for-byte.
  QA scenarios: happy: run `dart run scripts/qa/run_release_gates.dart --output .omo/evidence/moldo-release-readiness-audit/task-31/gate-summary-first.json` and `dart run scripts/qa/run_release_gates.dart --output .omo/evidence/moldo-release-readiness-audit/task-31/gate-summary-second.json` from separate clean process states; normalized summaries and golden/source checksums match. Failure: exact two mutations above yield exit 1 and named assertions. Revert only temp export mutations, stop emulator, copy then remove coverage/temp reports; `cleanup.log` proves ports free. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-31/`.
  Commit: N | draft `test(release): enforce complete readiness quality gates`.

- [ ] 32. Build, cryptographically verify and install signed Android/iOS artifacts (C1-C6)
  What to do / Must NOT do: use Todo 1 `source_snapshot.dart export` to create the exact baseline+accepted-patches source tree and verify its manifest/digest; never clone HEAD alone. Run the checked signing materializer/schema from Todos 4-5, inject `SOURCE_DIGEST`, build release AAB plus app-store-connect and development IPAs, verify certificates/entitlements/profiles/extension and secret scan, then install the AAB-derived signed APK and development release IPA on physical QA devices. Settings exposes read-only version/source digest for black-box verification. Never use debug/profile/simulator-only proof or upload.
  Parallelization: Wave 7 | Blocked by: 3-5,31 | Blocks: 33,34,F1-F4 | Can parallelize with: none.
  References: Todo 2 config validator; Todo 4 Android signer; Todo 5 iOS capabilities; `pubspec.yaml` version; `docs/DEPLOYMENT.md`.
  Acceptance criteria: RED exact commands: run Android validator on baseline debug-signed AAB and iOS validator on current no-extension app; both exit non-zero with `debug_signer`/`missing_extension`. GREEN: export source checksum equals Todo 31 accepted digest; materialize schema; build AAB and two IPAs with exact Todo 4/5 commands; Android AAB and pulled installed APK certificate SHA-256 both equal `MOLDO_ANDROID_CERT_SHA256`; app-store/development IPA TeamIdentifier/application IDs/entitlements/profile methods match schema; one TimerWidget `.appex`; version and in-app source digest match source manifest; secret scan finds no provider secret/token.
  QA scenarios: happy: install with exact `bundletool`/`adb` and `xcrun devicectl device install app` commands from Todos 4/5; launch via `adb -s "$ANDROID_DEVICE_ID" shell monkey -p "$MOLDO_ANDROID_APPLICATION_ID" 1` and `xcrun devicectl device process launch --device "$IOS_DEVICE_ID" "$MOLDO_IOS_APP_BUNDLE_ID"`; read Settings version/source digest and compare using `jq -e` action log. Failure: debug AAB, wrong digest, missing `.appex`, wrong profile and embedded sentinel secret each produce validator exit 1 before install. Uninstall QA bundles and securely delete exported source/extractions/temp keychain/key material; verify source worktree hashes unchanged except accepted plan patches. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-32/`.
  Commit: N | draft `build(release): prove signed Android and iOS artifacts`.

- [ ] 33. Execute native black-box journeys against the exact installed signed artifacts (C1-C6)
  What to do / Must NOT do: keep Patrol in earlier product/device todos, but add Android UIAutomator instrumentation at `android/app/src/androidTest/kotlin/com/beomseok/moldo/ReleaseReadinessTest.kt` and hostless iOS XCUITest at `ios/RunnerUITests/ReleaseReadinessTests.swift`. Add a `RunnerUITests` scheme whose build action contains only the UI-test bundle and has no Runner target dependency; the tests launch `XCUIApplication(bundleIdentifier: MOLDO_IOS_APP_BUNDLE_ID)`. These runners target the already-installed Todo 32 bundle IDs and must not rebuild/reinstall the app-under-test. Journeys use QA Firebase project/accounts with production adapters: provider/session/account, timer background/kill/reward, groups/attendance/kick/raid/feed, all games/rotation/restart/result, locale/theme/text critical states, logout/deletion. No Mock/debug shortcut.
  Parallelization: Wave 7 | Blocked by: 20,27-32 | Blocks: 34,F1-F4 | Can parallelize with: none.
  References: Todo 32 installed artifact IDs/digests; `integration_test/release_readiness_test.dart` as earlier white-box coverage; Todos 9-30; AndroidX UIAutomator and XCTest UI targets configured in this todo.
  Acceptance criteria: define `TASK32="$PWD/.omo/evidence/moldo-release-readiness-audit/task-32"`, `TASK33="$PWD/.omo/evidence/moldo-release-readiness-audit/task-33"`, `ARTIFACT_RECEIPT="$TASK32/artifact-receipt.json"`, `ANDROID_TEST_APK="$PWD/build/app/outputs/apk/androidTest/release/app-release-androidTest.apk"`, `IOS_DERIVED_DATA="$TASK33/ios-derived-data"`, and `IOS_XCTESTRUN_PATH_FILE="$TASK33/xctestrun-path.txt"`. RED: `dart run scripts/ci/verify_installed_release.dart --platform android --device-id "$ANDROID_DEVICE_ID" --application-id "$MOLDO_ANDROID_APPLICATION_ID.debug" --artifact-receipt "$ARTIFACT_RECEIPT" --output "$TASK33/red-android-identity.json"` and the iOS command with `--platform ios --device-id "$IOS_DEVICE_ID" --application-id "$MOLDO_IOS_APP_BUNDLE_ID.debug" --output "$TASK33/red-ios-identity.json"` each exit 1 `artifact_identity_mismatch`. GREEN preflight: run the validator for the real Android/iOS application IDs into `android-identity-before.json` and `ios-identity-before.json`; it pulls Android base APK and reads iOS device app metadata plus Settings diagnostics, proving signer/team ID, version/build, source digest and executable digest equal `ARTIFACT_RECEIPT`. Then `./android/gradlew -p android app:assembleReleaseAndroidTest`; `test -f "$ANDROID_TEST_APK"`; `adb -s "$ANDROID_DEVICE_ID" install -r "$ANDROID_TEST_APK"`; `adb -s "$ANDROID_DEVICE_ID" shell am instrument -w -r com.beomseok.moldo.test/androidx.test.runner.AndroidJUnitRunner`; `xcodebuild build-for-testing -workspace ios/Runner.xcworkspace -scheme RunnerUITests -derivedDataPath "$IOS_DERIVED_DATA" -destination "platform=iOS,id=$IOS_DEVICE_ID" SKIP_INSTALL=YES`; `dart run scripts/ci/resolve_xctestrun.dart --derived-data "$IOS_DERIVED_DATA" --scheme RunnerUITests --forbid-aut-bundle-id "$MOLDO_IOS_APP_BUNDLE_ID" --forbid-aut-path Runner.app --output "$IOS_XCTESTRUN_PATH_FILE"`; `IOS_XCTESTRUN_PATH="$(tr -d '\n' < "$IOS_XCTESTRUN_PATH_FILE")"`; and `xcodebuild test-without-building -xctestrun "$IOS_XCTESTRUN_PATH" -destination "platform=iOS,id=$IOS_DEVICE_ID" -only-testing:RunnerUITests/ReleaseReadinessTests` all exit 0. The resolver fails unless exactly one xctestrun exists and proves there is no Runner app install path, test-host dependency or AUT bundle install directive. Runners assert app identity before first action and emit JSON/JUnit; zero failures/duplicates/cross-state.
  QA scenarios: happy: full native journey twice with cold relaunch against the same installed source digest. After XCUITest, rerun `verify_installed_release.dart` into `android-identity-after.json` and `ios-identity-after.json`; normalize each before/after pair with `jq -S '{applicationId,bundleId,teamId,version,build,sourceDigest,signerSha256,executableSha256}'`, require `cmp` equality, and require `jq -e '.android.passed and .ios.passed and .sourceDigest==env.SOURCE_DIGEST and .installedIdentityUnchanged' "$TASK33/journey-summary.json"`. This post-test comparison is mandatory proof that neither instrumentation nor XCUITest replaced the Todo 32 app. Failure: install a copy with wrong digest in isolated temp package/bundle and preflight/first test fails before journey; QA-backend Admin fault flags exercise lost response, expired token, kick and deletion failures while production client has no test override. Delete QA users/groups/runs/fault flags, cancel alarms/Live Activities, uninstall test runners and QA apps, restore device settings, verify no XCTest/instrument process. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-33/`.
  Commit: N | draft `test(e2e): drive exact signed apps with native black-box journeys`.

- [ ] 34. Reconcile release documentation, observability, rollback and final evidence index (C1-C6)
  What to do / Must NOT do: update `docs/ARCHITECTURE.md`, `docs/TESTING.md`, `docs/DEPLOYMENT.md`, README and runbooks to match actual server authority, mock policy, timer background semantics, game replay, CI/signing and artifact validation. Remove Shorebird install/release steps from default CI and document OTA as disabled/out-of-scope until a separately approved plan supplies a real app ID and rollout policy. Add structured Sentry/Analytics event contracts with UID/token/content redaction. Replace the false “no personal data collected” statement with `docs/privacy/privacy-policy.md` and `docs/privacy/store-disclosures.md` covering collected categories, purposes, processors, retention, deletion and consent; user supplies/approves the operator/contact/retention/legal/store declarations and hosted policy URL. Build a final evidence index; do not claim or perform TestFlight/Play upload.
  Parallelization: Wave 7 integration | Blocked by: 31-33 | Blocks: F1-F4.
  References: existing docs; `lib/core/sentry_service.dart`; `lib/core/analytics_service.dart`; `shorebird.yaml`; all task evidence and final contracts.
  Acceptance criteria: RED `dart run scripts/qa/verify_evidence_index.dart --root .omo/evidence/moldo-release-readiness-audit` before consolidation exits 1 listing missing final index/receipts; redaction test with sentinel token/email and privacy-consistency test against the current README each exit 1. GREEN docs commands match CI; workflow contract proves default/tag runs cannot upload or invoke Shorebird; observability tests prove redaction/typed fields; privacy consistency maps every Auth/Firestore/Analytics/Performance/Sentry/social field to policy, retention, deletion and store disclosure; redacted user approval receipt and hosted policy URL exist. Rollback covers rules/server/client/data/native cases. Evidence verifier reports task 1-34 files, cleanup, digest chain and `externalUploads==0`.
  QA scenarios: happy: `dart run scripts/qa/verify_docs_commands.dart`; `dart run scripts/qa/verify_evidence_index.dart --root .omo/evidence/moldo-release-readiness-audit`; then `jq -e '.complete and .tasks==34 and .externalUploads==0' .omo/evidence/moldo-release-readiness-audit/task-34/evidence-index.json`. Failure: remove one cleanup receipt and inject token/email; verifier/redaction tests exit 1 naming both. Restore only evidence fixture, remove temp source/event fixtures, confirm no external release/upload and no residual process/port. Evidence: `.omo/evidence/moldo-release-readiness-audit/task-34/`.
  Commit: N | draft `docs(release): align operations observability and rollback evidence`.

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for the user's explicit okay before declaring complete.
- [ ] F1. Plan compliance audit — independent reviewer maps every C1-C6 requirement and Todo 1-34 acceptance line to fresh evidence; FAIL on missing RED/GREEN, command, signed artifact, state ID, cleanup receipt or dirty-scope proof. Output `.omo/evidence/moldo-release-readiness-audit/final/F1-plan-compliance.md` with APPROVE only when every row is proven.
- [ ] F2. Code quality/security review — independent reviewer audits strict types, pure Dart engine/thin ViewModel boundaries, Functions/Rules trust boundary, auth/token redaction, idempotency, concurrency, persistence migrations and no test/lint weakening. Re-run targeted adversarial commands. Output `F2-code-security.md`; any criterion-cited finding is blocking.
- [ ] F3. Real manual/visual QA — QA executor drives signed Android/iOS builds through all production-shaped journeys, captures fresh 105-state required screenshots and motion frames, then two read-only visual reviewers independently assess design-system/functional integrity and visual/CJK/accessibility fidelity. Any failed state fails the surface. Output action log, screenshots, cleanup and `F3-real-visual-qa.md`.
- [ ] F4. Scope fidelity/worktree audit — independent reviewer compares starting scope snapshot to final tree, proves every new delta is planned, all unrelated user changes remain byte-identical, no debug artifact/process/port/test account remains, and no store upload occurred. Output `F4-scope-cleanup.md`.

All F1-F4 are read-only and run in parallel only after Todo 34. Reviewers and coordinator may not modify source, plan, ownership map, evidence or ledgers. If any gate finds a blocker, the round ends `CHANGES_REQUESTED`; create a user-approved plan revision with a new numbered Todo 35+ and owned ranges, invalidate the source/artifact digest, execute that todo, rerun every downstream affected gate, then launch a fresh F1-F4 round. Surface results and wait for the user's explicit okay before declaring implementation complete.

## Commit strategy

- This plan does not pre-authorize git commits. Each todo records a Conventional Commit draft but leaves changes unstaged unless the user separately authorizes commits.
- If authorized later, commit one logical todo or tightly coupled dependency group at a time; never stage unrelated pre-existing changes. Before staging, run the Todo 1 scope guard, create NUL-delimited `owned-paths.nul`, then `xargs -0 git add -- < owned-paths.nul`, `git diff --cached --check`, and assert `git diff --cached --name-only` is a subset of the allowlist.
- Suggested sequence: `test(release)` guard → `fix(bootstrap)`/platform `build` → `feat(contracts)`/`feat(backend)` → auth/account fixes → group fixes/tests → timer refactor/fixes → game fixes → UI fixes/goldens → release tests/docs.
- Every authorized commit must build/test green for its dependency wave and include footer `Plan: .omo/plans/moldo-release-readiness-audit.md`. No WIP commits, autosquash of user commits, rebases or history rewrites without separate approval.

## Success criteria

- C1: a clean temporary clone produces analyzer/test-green, release-signed non-debug Android AAB and correctly signed iOS IPA with Apple Sign-In and TimerWidget entitlements; both install and launch on physical devices without untracked local configuration.
- C2: production trust initialization is fail-closed; Google/Apple/Kakao/Naver identities are verified and UID-stable; biometrics never creates an account; account switch/logout/deletion leaves no prior-user Auth/Firestore/Hive/provider state.
- C3: every timer transition is defined by the pure state machine; foreground/background/cold-start/OS-kill produce identical credited totals under documented semantics; <60 seconds yields no credit; each valid session produces exactly one server result/reward/notification/optional raid contribution.
- C4: membership, invite, dated attendance/pass, kick/leave/delete, feed/report, 25-member queries, raid contribution and reward invariants hold under malformed input, stale roles, concurrency, lost responses and replay; Firestore Rules reject all direct protected writes.
- C5: all four games have bounded deterministic runs, one terminal result, cancellable restart/dispose/background behavior, server-replayed score/damage, correct explicit group routing and accessible responsive controls.
- C6: the 105-state manifest is complete; all required profile goldens are fresh; zero overflow/exception/unsafe-inset/hidden-critical-action/CJK/accessibility failures; signed-device native black-box journeys pass on Android and iOS.
- Quality: format, analyzer, Flutter suite, Functions lint/typecheck/test, Firebase emulator suite, UI matrix, earlier Patrol suites, signed native black-box journeys and artifact validators all exit 0 with no skipped/only tests or suppressions added.
- Safety: Todo 1 scope guard proves unrelated dirty paths unchanged; every task/final evidence directory contains required RED/GREEN/QA/scope/cleanup files; no server/emulator/app process, port, test account, notification, Live Activity, temp key/config or extraction remains.
- Release boundary: documentation matches executable reality, observability redacts secrets/PII, rollback/migration paths are tested, and no Play/App Store/TestFlight upload or rollout occurs without separate explicit authorization.

### Appendix A — Canonical 105-state UI manifest

Profile definitions: P0=393×852 KO dark 1.0; P1=393×852 EN light 1.0; P2=320×568 KO dark 1.0; P3=360×640 EN light 1.3; P4=412×915 KO light 2.0; P5=852×393 KO dark 1.0; P6=915×412 EN light 2.0; P7=280×653 KO dark 1.0; P8=744×1133 EN light 1.0; P9=1133×744 KO dark 1.3; P10=600×480 EN dark 1.3; P11=393×852 KO dark 1.3 with keyboard inset 336. `VIS` means zero exception/overflow/unsafe-bound/CJK/touch-target failure. Every golden path is deterministically formed as `test/goldens/release/{stateId}_{profileId}.png`; motion states also emit `_rest`, `_mid100ms`, `_settled`.

| ID | Route/widget | Deterministic fixture/state | Required profiles | Critical control / interaction oracle |
| --- | --- | --- | --- | --- |
| A01 | `AuthGate` | Firebase unavailable/fatal retry | P0,P1,P2,P5,P6 | VIS; Retry only, no tab semantics |
| A02 | `AuthGate` | auth initialization loading | P0,P1,P2,P5 | VIS; progress + loading label |
| A03 | `GlassmorphicLoginScreen` | Android providers | P0,P1,P2,P5,P6 | VIS; Google/Kakao/Naver each tappable |
| A04 | `GlassmorphicLoginScreen` | iOS providers | P0,P1,P2,P5,P6 | VIS; adds Apple, no clipped provider |
| A05 | `GlassmorphicLoginScreen` | saved valid biometric option | P0,P1,P2,P5 | VIS; biometric + provider fallback |
| A06 | `GlassmorphicLoginScreen` | provider request in progress | P0,P1,P5 | VIS; duplicate taps disabled/cancel handled |
| A07 | `GlassmorphicLoginScreen` | typed provider error toast | P0,P1,P2,P5 | VIS; complete error + retry |
| A08 | `SegaConfirmDialog` | post-login biometric enrol | P0,P1,P2,P5,P6,P11 | VIS; confirm/cancel keyboard reachable |
| A09 | native auth surface | Google/Apple/Kakao/Naver/biometric native sheet | physical Android+iOS light/dark | cancel/success/error return to correct app state |
| S01 | native splash | light/dark cold start | P0,P1,P2,P8 | no blank/black frame; settles to A/S state |
| S02 | `TabPage` | Timer selected | P0,P1,P2,P4,P5,P6,P8,P9,P10 | VIS; selected semantics Timer |
| S03 | `TabPage` | Square selected | P0,P1,P2,P4,P5,P6,P8,P9,P10 | VIS; selected semantics Square |
| S04 | `TabPage` | Garden selected | P0,P1,P2,P4,P5,P6,P8,P9,P10 | VIS; selected semantics Garden |
| S05 | `TabPage` | My Page selected | P0,P1,P2,P4,P5,P6,P8,P9,P10 | VIS; selected semantics My Page |
| S06 | `IndexedStack` | switch tabs during active timer | P0,P2,P5,P8 | timer session/state preserved |
| S07 | `SettingsScreen` route | pushed from My Page | P0,P1,P2,P5,P6,P8 | back/settings controls reachable |
| S08 | `SegaBottomNav` | max home-indicator/system inset | P0,P2,P5,P7,P10 | VIS; four ≥44×44 items above inset |
| S09 | app shell | KO↔EN + system/light/dark transition | P0,P1,P3,P4,P6 | no stale/mixed theme or truncated nav label |
| T01 | `TimerScreen` | idle personal summary | P0,P2,P4,P5,P6,P8,P9 | VIS; setup/start reachable |
| T02 | `TimerScreen` | idle personal detail expanded | P0,P2,P4,P5,P6,P8 | VIS; every setting/action reachable |
| T03 | `TimerScreen` | idle group summary | P0,P2,P4,P5,P6,P8 | VIS; group identity/rule complete |
| T04 | `TimerScreen` | group detail rule on/off | P0,P2,P4,P5,P6,P8 | toggle state/action remains visible |
| T05 | `TimerScreen` | quick-start ready | P0,P2,P5,P6 | one Start action, no duplicate |
| T06 | subject dialog | personal empty/prefilled | P0,P2,P4,P5,P6,P11 | submit/cancel with keyboard reachable |
| T07 | subject dialog | group subject/status | P0,P2,P4,P5,P6,P11 | group label + submit reachable |
| T08 | `TimerScreen` | focusing | P0,P2,P4,P5,P6,P8,P9 | pause/interrupt; dial bounded |
| T09 | `TimerScreen` | paused focus | P0,P2,P4,P5,P6 | resume/finish/abort semantics |
| T10 | roulette | break-ready rolling | P0,P2,P5,P6 | rest/mid/settled motion; no layout jank |
| T11 | roulette | break-ready settled | P0,P2,P4,P5,P6 | break duration + start action complete |
| T12 | `TimerScreen` | breaking + Game Zone banner | P0,P2,P4,P5,P6,P8 | pause/banner/remaining time reachable |
| T13 | `TimerScreen` | paused break | P0,P2,P4,P5,P6 | resume/focus transition one action |
| T14 | `TimerScreen` | daily goal completed | P0,P2,P4,P5,P6 | finish/report action reachable |
| T15 | confirm dialog | focus interrupt | P0,P2,P4,P5,P6 | continue/interrupt complete |
| T16 | confirm dialog | break interrupt | P0,P2,P4,P5,P6 | continue/focus complete |
| T17 | confirm dialog | reset session | P0,P2,P4,P5,P6 | cancel/reset safe order |
| T18 | score sheet | scores 1–5 + scroll endpoint | P0,P2,P4,P5,P6,P8 | selected score + submit always reachable |
| T19 | reward dialog | personal result | P0,P2,P4,P5,P6 | exact server result + close |
| T20 | reward dialog | group boss loading | P0,P2,P4,P5,P6 | progress/cancel/error timeout |
| T21 | reward dialog | group boss active | P0,P2,P4,P5,P6 | raid/damage/result + close |
| T22 | reward dialog | group boss defeated | P0,P2,P4,P5,P6 | settlement/reward complete |
| T23 | reward comment | keyboard + blocked content confirm | P0,P2,P4,P5,P6,P11 | field/validation/submit reachable |
| T24 | daily-goal dialog | bonus result | P0,P2,P4,P5,P6 | bonus once + close |
| T25 | therapy sheet | breathing phases + pause | P0,P2,P4,P5,P6,P8 | start/pause/close; reduced motion |
| T26 | therapy sheet | sounds/scroll/volume endpoints | P0,P2,P4,P5,P6,P8 | every sound/slider/close reachable |
| T27 | timer timeline | empty + populated segments | P0,P2,P4,P5,P6,P8 | typed segments readable/scrollable |
| T28 | setup sheet | supported wired state or removed fixture | P0,P2,P4,P5,P6 | no unreachable production code |
| T29 | `TimerScreen` | awaiting-focus-confirmation + degraded notification permission | P0,P2,P4,P5,P6 | explicit resume action/guidance; no phantom focus or dormant achievement modal |
| G01 | `SocialFeedScreen` | explore loading/empty/populated | P0,P2,P4,P5,P6,P7,P8,P9 | retry/empty/create/card states distinct |
| G02 | social category row | all six filters | P0,P2,P4,P5,P6,P7 | filter scroll/tap and selected semantics |
| G03 | group card | public/private/waiting/joined/min-level/long | P0,P2,P4,P5,P6,P7 | full name/metadata + correct action |
| G04 | My Groups | global empty/not-joined/populated | P0,P2,P4,P5,P6,P8 | correct empty distinction + card entry |
| G05 | join flow | permanently kicked | P0,P2,P4,P5 | blocked reason and dismiss |
| G06 | join flow | minimum level blocked | P0,P2,P4,P5 | requirement and dismiss |
| G07 | invite dialog | blank/invalid/approval/success | P0,P2,P4,P5,P6,P11 | input/error/join/cancel keyboard reachable |
| G08 | create dialog | all validation/form/schedule/privacy states | P0,P2,P4,P5,P6,P8,P11 | every field, error and submit reachable |
| G09 | time picker | dial + keyboard-entry | P0,P2,P4,P5,P6,P11 | valid/cancel and complete labels |
| G10 | group detail | loading/missing/permission/malformed | P0,P2,P4,P5,P6,P8 | typed retry, never false empty |
| G11 | detail AppBar | creator/member + long group name | P0,P2,P4,P5,P6,P7 | full accessible title + actions/menu |
| G12 | attendance | none/on-time/late/checked/excused/confirms | P0,P2,P4,P5,P6 | one legal action/result per state |
| G13 | detail toast | meeting reminder | P0,P2,P4,P5 | readable/nonblocking/dismiss timing |
| G14 | Live tab | loading/empty/25-member grid | P0,P2,P4,P5,P6,P7,P8,P9 | adaptive complete member cells |
| G15 | member card | idle/focus/break/overtime/long status | P0,P2,P4,P5,P6,P7 | status/time/nickname no overflow |
| G16 | mate profile | long identity + weekly chart/tooltip | P0,P2,P4,P5,P6,P8 | close/chart tooltip/day columns |
| G17 | boss panel | active/defeated + creator/member | P0,P2,P4,P5,P6,P8 | raid ID/HP/action/result complete |
| G18 | guestbook | empty/long/blinded/keyboard | P0,P2,P4,P5,P6,P8,P11 | field/post/report/scroll reachable |
| G19 | guestbook confirm | blocked content/report/toast | P0,P2,P4,P5,P6,P11 | confirm/cancel and one report |
| G20 | focus ranking | loading/empty/25 rows/long names | P0,P2,P4,P5,P6,P8 | complete ordered rows/scroll |
| G21 | game ranking | loading/empty/four games | P0,P2,P4,P5,P6,P8 | tabs/card match included/navigation |
| G22 | settings dialog | every field/keyboard/validation | P0,P2,P4,P5,P6,P8,P11 | title, fields, save/cancel reachable |
| G23 | delete confirm | creator delete | P0,P2,P4,P5,P6 | destructive label + cancel/default focus |
| G24 | leave confirm | regular member | P0,P2,P4,P5,P6 | leave/cancel + consequence |
| G25 | leave/delete | sole creator | P0,P2,P4,P5,P6 | delegation/delete policy complete |
| G26 | creator delegation | loading/empty/selected/25 members | P0,P2,P4,P5,P6,P8 | wrapping title/list/select/confirm |
| G27 | member management | requests empty/populated | P0,P2,P4,P5,P6,P8 | approve/reject one action |
| G28 | member management | members/kick confirm | P0,P2,P4,P5,P6,P8 | full list/kick/cancel reachable |
| G29 | detail bottom bar | focus action + synced/invalid group | P0,P2,P4,P5,P6,P7 | adaptive height, action state correct |
| G30 | modal overlay | create/update/error toast | P0,P2,P4,P5,P6,P11 | toast readable, modal controls remain usable |
| Z01 | `GameZoneScreen` | zero/nonzero scores personal/group | P0,P1,P2,P5,P6,P8 | explicit group/raid + cards reachable |
| Z02 | game cards | four cards + long localized copy | P0,P1,P2,P5,P6,P8 | title/description/score/start complete |
| Z03 | GameZone overlays | highscore/damage/share/error | P0,P1,P2,P5,P6 | one result/dialog action |
| Z04 | Slasher | initial/active/crowded/low-life/complete | P0,P1,P2,P5,P6,P8 | HUD/instructions/input/exit; rotation stable |
| Z05 | Stroop | active/O-X/timeout/low-life/complete | P0,P1,P2,P5,P6,P8 | non-color cue/buttons/timer; rotation stable |
| Z06 | Breathe | feedback 0/9/10 cycles/complete | P0,P1,P2,P5,P6,P8 | one tap/cycle/cue/exit; reduced motion |
| Z07 | Card Match | flip/mismatch/matched/timeout/clear/restart | P0,P1,P2,P5,P6,P8 | 4×4 + HUD/retry/exit all reachable |
| Z08 | all games | rotate during active run | P2,P5,P6,P8 | run ID/state preserved, no duplicate result |
| Z09 | all games | light/dark enter/leave | P0,P1,P5 | no mixed-theme seam/stale game |
| M01 | `MyPageScreen` | Hive/server loading | P0,P1,P2,P4,P5,P6,P8 | progress + no stale user data |
| M02 | `MyPageScreen` | no study data | P0,P1,P2,P4,P5,P6,P8 | true empty + start action |
| M03 | `MyPageScreen` | populated stats/chart tooltip | P0,P1,P2,P4,P5,P6,P8 | three stats constrained + tooltip |
| M04 | Goldilocks | none/insufficient/invalid/success | P0,P1,P2,P4,P5,P6,P8 | full heading/result/error action |
| M05 | roadmap | levels 1–5/streak/booster | P0,P1,P2,P4,P5,P6,P8 | progress/labels no overlap |
| M06 | weekly stamps | seven-day variants | P0,P1,P2,P4,P5,P6,P8 | all seven distinguishable/accessibility |
| M07 | routines | empty/today/completed | P0,P1,P2,P4,P5,P6,P8 | add/edit/today state |
| M08 | routine dialog | create/edit/delete/keyboard | P0,P1,P2,P4,P5,P6,P8,P11 | field/save/delete/cancel reachable |
| M09 | history timeline | empty/collapsed/expanded/long/swipe | P0,P1,P2,P4,P5,P6,P8 | row/date/score/laps/delete complete |
| M10 | goal dialog | min/max/invalid/keyboard | P0,P1,P2,P4,P5,P6,P8,P11 | input/error/save/cancel reachable |
| M11 | Garden | loading | P0,P1,P2,P4,P5,P6,P8 | progress + no stale user state |
| M12 | Garden | levels 1–5/XP endpoints | P0,P1,P2,P4,P5,P6,P8 | tree/progress/labels complete |
| M13 | quests | incomplete/claimable/claimed | P0,P1,P2,P4,P5,P6,P8 | one claim + status semantics |
| M14 | shop | insufficient/owned/equipped/long EN | P0,P1,P2,P4,P5,P6,P8 | gem/header/item/action complete |
| M15 | Settings | KO/EN | P0,P1,P2,P4,P5,P6,P8 | locale selection + full labels |
| M16 | Settings | system/light/dark | P0,P1,P2,P4,P5,P6,P8 | three buttons adaptive/selected |
| M17 | Settings | biometric unsupported/enabled/disabled | P0,P1,P2,P4,P5,P6,P8 | typed state/toggle/error |
| M18 | Settings | notifications on/off/denied | P0,P1,P2,P4,P5,P6,P8 | toggle/permission guidance |
| M19 | Settings | logout/delete confirms/errors/success | P0,P1,P2,P4,P5,P6,P8,P11 | destructive flows complete/recoverable |

### Appendix B — Frozen machine ownership map

The authoritative allowlist is `.omo/plans/moldo-release-readiness-audit-owned-ranges.yaml`. It was revised under the user's 2026-07-18 planning approval to add the exposed Android Naver credential removal path and privacy/store-disclosure artifacts; every earlier digest and baseline is stale. Each key below resolves directly to the same numbered YAML task. Existing code is constrained by qualified AST symbols, JSON/plist/YAML keys, or literal capture-time anchors. Files absent at planning time use exact `new_files`, typed `new_files_under`, or exact `prior_task_files` references. `validate-ownership` rejects unknown fields, duplicate keys, glob metacharacters, ellipses, unresolved symbols/anchors, an incorrect predecessor, and a manifest digest that differs from this approved plan artifact. The approved SHA-256 is `38d0cd331a65f76047f216456b75eb7a6b9887e0f7838ab3b738f6bf13939fd2`. A scope expansion requires a plan revision and new user approval.

| Todo | Frozen manifest key |
| --- | --- |
| 1 | `tasks."1"` |
| 2 | `tasks."2"` |
| 3 | `tasks."3"` |
| 4 | `tasks."4"` |
| 5 | `tasks."5"` |
| 6 | `tasks."6"` |
| 7 | `tasks."7"` |
| 8 | `tasks."8"` |
| 9 | `tasks."9"` |
| 10 | `tasks."10"` |
| 11 | `tasks."11"` |
| 12 | `tasks."12"` |
| 13 | `tasks."13"` |
| 14 | `tasks."14"` |
| 15 | `tasks."15"` |
| 16 | `tasks."16"` |
| 17 | `tasks."17"` |
| 18 | `tasks."18"` |
| 19 | `tasks."19"` |
| 20 | `tasks."20"` |
| 21 | `tasks."21"` |
| 22 | `tasks."22"` |
| 23 | `tasks."23"` |
| 24 | `tasks."24"` |
| 25 | `tasks."25"` |
| 26 | `tasks."26"` |
| 27 | `tasks."27"` |
| 28 | `tasks."28"` |
| 29 | `tasks."29"` |
| 30 | `tasks."30"` |
| 31 | `tasks."31"` |
| 32 | `tasks."32"` |
| 33 | `tasks."33"` |
| 34 | `tasks."34"` |
