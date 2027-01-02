#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"; mkdir -p "$OUT_DIR"
command -v xcodegen >/dev/null || brew install xcodegen
cd "$ROOT/iOS"
xcodegen generate
rm -rf build
xcodebuild -project KeyK-iOS.xcodeproj -scheme KeyKApp -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO \
  -IDEBuildingContinueBuildingAfterErrors=YES build 2>&1 | tee build.log \
  || { echo "===== TỔNG HỢP LỖI ====="; grep -E "error:" build.log | sort -u; exit 1; }
TMP="$(mktemp -d)"; mkdir "$TMP/Payload"
cp -R build/Build/Products/Release-iphoneos/KeyKApp.app "$TMP/Payload/"
APP="$TMP/Payload/KeyKApp.app"
# ký ad-hoc từ trong ra ngoài; chỉ giữ App Group (iCloud cần tài khoản nhà phát triển)
find "$APP" -name '*.framework' -type d -depth -exec codesign -f -s - {} \;
codesign -f -s - --entitlements Keyboard/Keyboard.entitlements "$APP/PlugIns/KeyKKeyboard.appex"
codesign -f -s - --entitlements Keyboard/Keyboard.entitlements "$APP"
(cd "$TMP" && zip -qry "$OUT_DIR/KeyK.ipa" Payload)
