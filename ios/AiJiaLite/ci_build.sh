#!/bin/bash
# 爱家Lite iOS 构建脚本（最低 iOS 13.0，UIKit）。可在 GitHub Actions 或本地 macOS 运行。
set -u
cd "$(dirname "$0")"

echo "==> Xcode:"
xcodebuild -version

echo "==> Generate Xcode project"
xcodegen generate || exit 1

echo "==> Build (Release, iphoneos, unsigned)"
xcodebuild \
  -project AiJiaLite.xcodeproj \
  -scheme AiJiaLite \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  IPHONEOS_DEPLOYMENT_TARGET=13.0 \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build > build.log 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  echo "!!! Build failed (exit $rc). Last 120 lines of build.log:"
  tail -120 build.log
  exit 1
fi

APP="build/Build/Products/Release-iphoneos/AiJiaLite.app"
if [ ! -d "$APP" ]; then
  echo "!!! App bundle not found: $APP"
  tail -60 build.log
  exit 1
fi

echo "==> Result"
ls -la "$APP"
echo "--- Mach-O build version ---"
xcrun vtool -arch arm64 -show "$APP/AiJiaLite" 2>/dev/null | grep -A3 "LC_BUILD_VERSION\|LC_VERSION_MIN" || true
echo "--- Info.plist MinimumOSVersion ---"
/usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$APP/Info.plist" 2>/dev/null || echo "(not set by build)"

echo "==> Package unsigned IPA"
rm -rf Payload AiJiaLite-unsigned.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry AiJiaLite-unsigned.ipa Payload
ls -la AiJiaLite-unsigned.ipa
echo "==> Done"
