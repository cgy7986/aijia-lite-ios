#!/bin/bash
# 爱家Lite iOS 构建脚本（最低 iOS 10.0，UIKit）。可在 GitHub Actions 或本地 macOS 运行。
set -u
cd "$(dirname "$0")"

echo "==> Xcode:"
xcodebuild -version

echo "==> Generate Xcode project"
xcodegen generate || exit 1

APP="build/Build/Products/Release-iphoneos/AiJiaLite.app"

build_with_target() {
  local tgt="$1"
  xcodebuild \
    -project AiJiaLite.xcodeproj \
    -scheme AiJiaLite \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath build \
    IPHONEOS_DEPLOYMENT_TARGET="$tgt" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build > build.log 2>&1
  return $?
}

MODE="10.0"
echo "==> Build attempt 1: IPHONEOS_DEPLOYMENT_TARGET=10.0"
if ! build_with_target 10.0; then
  echo "!!! Build with 10.0 failed. Last 60 lines of build.log:"
  tail -60 build.log
  echo "==> Build attempt 2: IPHONEOS_DEPLOYMENT_TARGET=12.0 (supported by current Xcode), then patch minos to 10.0"
  MODE="patched-12.0-to-10.0"
  rm -rf build
  if ! build_with_target 12.0; then
    echo "!!! Fallback build with 12.0 failed too. Last 100 lines of build.log:"
    tail -100 build.log
    exit 1
  fi
fi

if [ ! -d "$APP" ]; then
  echo "!!! App bundle not found: $APP"
  exit 1
fi

if [ "$MODE" != "10.0" ]; then
  BIN="$APP/AiJiaLite"
  echo "==> Patch Mach-O minos 12.0 -> 10.0 (arm64) with vtool"
  cp "$BIN" "$BIN.orig"
  if ! xcrun vtool -arch arm64 -set-build-version 2 10.0 18.0 -replace -output "$BIN" "$BIN.orig"; then
    echo "!!! vtool patch failed"
    exit 1
  fi
  rm -f "$BIN.orig"
  if /usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$APP/Info.plist" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Set :MinimumOSVersion 10.0" "$APP/Info.plist"
  else
    /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string 10.0" "$APP/Info.plist"
  fi
fi

echo "==> Result ($MODE)"
ls -la "$APP"
echo "--- Mach-O build version ---"
xcrun vtool -arch arm64 -show "$APP/AiJiaLite" | grep -A3 "LC_BUILD_VERSION\|LC_VERSION_MIN" || true
echo "--- Info.plist MinimumOSVersion ---"
/usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$APP/Info.plist" 2>/dev/null || echo "(not set by build)"
echo "--- Embedded Swift dylibs ---"
ls "$APP/Frameworks" 2>/dev/null | head -20 || echo "(none)"
echo "$MODE" > build_mode.txt
echo "MODE=$MODE" >> "${GITHUB_ENV:-/dev/null}" 2>/dev/null || true

echo "==> Package unsigned IPA"
rm -rf Payload AiJiaLite-unsigned.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry AiJiaLite-unsigned.ipa Payload
ls -la AiJiaLite-unsigned.ipa
echo "==> Done"
