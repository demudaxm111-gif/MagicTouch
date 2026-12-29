#!/bin/bash
set -euo pipefail
udid=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
print(next(d["udid"] for k in reversed(list(devices)) if ".iOS-" in k for d in devices[k] if d["name"].startswith("iPhone")))
')
xcrun simctl boot "$udid" || xcrun simctl bootstatus "$udid" -b
xcodebuild -project MagicTouch.xcodeproj -target MagicTouch -configuration Release \
  -sdk iphonesimulator ARCHS="$(uname -m)" CODE_SIGNING_ALLOWED=NO \
  CONFIGURATION_BUILD_DIR="$PWD/build/simulator" build
app="$PWD/build/simulator/MagicTouch.app"
codesign --force --sign - "$app"
bundle=local.magictouch.ios.trackpad
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$app"
xcrun simctl launch "$udid" "$bundle"
folder=$(xcrun simctl get_app_container "$udid" "$bundle" data)
for tick in {1..30}; do
  if test -f "$folder/Documents/ui-ready"; then break; fi
  sleep 1
done
xcrun simctl io "$udid" screenshot dist/preview.png
test "$(cat "$folder/Documents/ui-ready")" = ready
