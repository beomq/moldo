#!/usr/bin/env bash
# App Store에 올릴 수 있게 서명한 IPA를 만든다.
#
#   ASC_KEY_PATH=... ASC_KEY_ID=... ASC_ISSUER_ID=... scripts/ci/build_ipa.sh <출력 폴더>
#
# 인증서와 프로필 파일을 보관하지 않는다. 서명하지 않은 보관본을 만든 뒤, 내보낼 때
# App Store Connect 키로 Apple의 클라우드 서명을 받는다.
set -euo pipefail

output="${1:?출력 폴더를 지정하세요.}"
: "${ASC_KEY_PATH:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"

team_id=Q4E6NKD9VN
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
archive="$work/Runner.xcarchive"
app="$archive/Products/Applications/Runner.app"

flutter build ios --release --config-only --no-codesign \
  --dart-define=ENV=prod \
  "--dart-define=SENTRY_DSN=${SENTRY_DSN:-}"

xcodebuild archive -quiet \
  -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive" \
  CODE_SIGNING_ALLOWED=NO

# 내보내기는 보관본의 서명에서 권한을 읽는다. 서명이 없으면 Apple 로그인과 앱 그룹이
# 빠진 채로 배포되므로 권한만 담은 임시 서명을 넣어 둔다.
#
# 정적 프레임워크는 Xcode가 번들 ID와 다른 이름으로 서명해 두는데, 그대로 내보내면
# App Store가 서명을 거부하므로 번들 ID로 다시 서명한다.
for framework in "$app"/Frameworks/*.framework; do
  codesign --force --sign - \
    --identifier "$(plutil -extract CFBundleIdentifier raw "$framework/Info.plist")" \
    "$framework"
done
codesign --force --sign - \
  --entitlements ios/TimerWidget/TimerWidget.entitlements \
  "$app/PlugIns/TimerWidget.appex"
# 저장소의 권한 파일은 개발용 푸시를 가리킨다. 스토어 앱은 운영용으로 받는다.
cp ios/Runner/Runner.entitlements "$work/Runner.entitlements"
plutil -replace aps-environment -string production "$work/Runner.entitlements"
codesign --force --sign - --entitlements "$work/Runner.entitlements" "$app"

cat > "$work/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$team_id</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath "$archive" \
  -exportPath "$work/export" \
  -exportOptionsPlist "$work/ExportOptions.plist" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"

# 권한이 빠진 앱은 심사와 실행 때에야 드러나므로 올리기 전에 막는다.
ipa="$(ls "$work"/export/*.ipa)"
unzip -q "$ipa" -d "$work/ipa"
signed="$work/ipa/Payload/Runner.app"
require_entitlement() {
  codesign -d --entitlements - --xml "$1" 2>/dev/null | grep -qF "$2" || {
    echo "$(basename "$1")에 $2 권한이 없습니다." >&2
    exit 1
  }
}
require_entitlement "$signed" com.apple.developer.applesignin
require_entitlement "$signed" '<key>aps-environment</key><string>production</string>'
require_entitlement "$signed" group.com.beomseok.moldo.shared
require_entitlement "$signed/PlugIns/TimerWidget.appex" group.com.beomseok.moldo.shared
# --deep은 안쪽 번들의 서명 조건이 어긋난 것을 놓치므로 하나씩 확인한다.
for bundle in "$signed"/Frameworks/*.framework "$signed"/PlugIns/*.appex "$signed"; do
  codesign --verify --strict "$bundle"
done

mkdir -p "$output"
cp "$ipa" "$output/moldo.ipa"
echo "$output/moldo.ipa"
