#!/usr/bin/env bash
# 에뮬레이터에서 E2E를 돌리고, 실패하면 까닭을 가려 E2E_RESULT 파일에 적는다.
#   lost   테스트가 시작되기 전에 에뮬레이터나 연결이 사라졌다. 새 에뮬레이터로 한 번 더 해도 된다.
#   failed 테스트가 시작됐거나 앱이 죽었다. 다시 하지 않는다.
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

has_died() { grep -qE "Process: $app|Fatal signal .*$app|ANR in $app" "$device_log"; }
has_begun() { grep -qE "I/flutter .*[0-9]{2}:[0-9]{2} \+[0-9]+" "$log"; }

if has_died || has_begun; then
  echo failed > "$result"
fi
echo "E2E: $(cat "$result")"
exit 1
