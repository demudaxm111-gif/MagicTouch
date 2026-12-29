#!/bin/bash
set -euo pipefail
xcodebuild -version
plutil -lint App/Info.plist
xcodebuild -project MagicTouch.xcodeproj -target MagicTouch -configuration Release \
  -sdk iphoneos CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  ARCHS=arm64 CONFIGURATION_BUILD_DIR="$PWD/build/device" build
app="$PWD/build/device/MagicTouch.app"
test -x "$app/MagicTouch"
xcrun lipo -verify_arch arm64 "$app/MagicTouch"
plutil -lint "$app/Info.plist"
otool -L "$app/MagicTouch"
mkdir -p dist/Payload
ditto "$app" dist/Payload/MagicTouch.app
cd dist
/usr/bin/zip -qry MagicTouch.ipa Payload
unzip -t MagicTouch.ipa
