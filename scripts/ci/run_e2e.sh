#!/usr/bin/env bash
# 에뮬레이터에서 E2E를 돌리고, 실패하면 까닭을 가려 E2E_RESULT 파일에 적는다.
#   lost   앱을 시험하지 못했다. 에뮬레이터가 사라졌거나 앱에 닿지 못했다. 새 에뮬레이터로 한 번 더 한다.
#   failed 테스트가 실패했거나, 앱이 죽었거나, 앱에 닿은 뒤에 멈췄다. 다시 하지 않는다.
# 남는 틈: 앱이 켜지다가 기록 없이 한 번만 멈추면 두 번째에 통과한다. 경고와 logcat은 남는다.
set -uo pipefail

app=com.beomseok.moldo
device=emulator-5554
result="${E2E_RESULT:?}"
log="$(mktemp)"
device_log="$(mktemp)"

# 도중에 이 스크립트까지 끊기면 이 값이 남는다.
echo lost > "$result"

timeout 8m flutter drive \
  --driver test_driver/integration_test.dart \
  --target integration_test/timer_flow_test.dart \
  --use-application-binary build/app/outputs/flutter-apk/app-debug.apk \
  -d "$device" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if [ "$status" -eq 0 ]; then
  echo passed > "$result"
  exit 0
fi

timeout 30s adb -s "$device" logcat -d -v threadtime > "$device_log" 2>/dev/null || true
echo "::group::logcat"
grep -E "FATAL|AndroidRuntime|Fatal signal|lowmemorykiller|flutter|$app" "$device_log" | tail -n 200 || true
echo "::endgroup::"

# 네이티브로 죽은 줄에는 앱 이름의 뒤 15자만 남는다.
has_died() {
  grep -qE "Process: $app|>>> $app <<<|Process $app \(pid [0-9]+\) has died|lowmemorykiller: Kill '$app'|ANR in $app|Fatal signal .*\.beomseok\.moldo" "$device_log"
}
has_failed() { grep -qE "Some tests failed|Failure Details" "$log"; }
has_reached() { grep -q "VMServiceFlutterDriver: Connected to Flutter application" "$log"; }
is_alive() { [ "$(timeout 20s adb -s "$device" get-state 2>/dev/null)" = device ]; }

if has_died || has_failed || { is_alive && has_reached; }; then
  echo failed > "$result"
fi
echo "E2E: $(cat "$result")"
exit 1
