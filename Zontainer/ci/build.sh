#!/bin/bash
# Zontainer/ci/build.sh — build Xcode → IPA cho Zontainer (fork LiveContainer).
# Gọi bởi: package_engine.py xcode (workflow Package, chức năng "🛠️ Build Xcode → IPA").
# Thư mục hiện tại = Zontainer/. Chuyển từ build.yml gốc, bỏ phần bump version,
# commit-back và nightly release (Package tự tạo Release nháp).
#
# Vào:  OUT_DIR   nơi đặt IPA thành phẩm (bắt buộc)
#       CI_CACHE  nơi cache file tải về (LibXray), workflow lưu giữa các lần chạy
# Ra:   $OUT_DIR/Zontainer_<version>.ipa
#       $OUT_DIR/Zontainer_<version>+SideStore.ipa
set -euo pipefail

: "${OUT_DIR:?thiếu OUT_DIR}"
CI_CACHE="${CI_CACHE:-/tmp/ci-cache}"
mkdir -p "$OUT_DIR" "$CI_CACHE"

export scheme=LiveContainer
export archive_path=archive
LIBXRAY_VER=v26.10.17

VER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" LiveContainer/Info.plist)
echo "📦 Zontainer $VER"

# ── 1. litehook: repo cha không mang submodule của thư mục con → clone thẳng ──
if [ ! -f litehook/src/litehook.c ]; then
  rm -rf litehook
  git clone --quiet --depth=1 https://github.com/LiveContainer/litehook litehook
fi

# ── 2. OpenSSL.xcframework ──
[ -d Dependencies/OpenSSL.xcframework ] || sh ci/prepare_dependencies.sh

# ── 3. LibXray (VPN theo app) — cache theo phiên bản ──
ZIP="$CI_CACHE/libxray-apple-cgo-$LIBXRAY_VER.zip"
if [ ! -f "$ZIP" ]; then
  curl -L --fail --retry 3 --retry-delay 5 --retry-all-errors -o "$ZIP" \
    "https://github.com/XTLS/libXray/releases/download/$LIBXRAY_VER/libxray-apple-cgo.zip" \
  || curl -L --fail --retry 3 --retry-delay 5 -o "$ZIP" \
    "https://muse.ai/files/1355686697625009/1680771320058358/nlcugm6jrzeibboi8eope6xn/libxray-apple-cgo-$LIBXRAY_VER.zip"
fi
rm -rf /tmp/libxray && unzip -o -q "$ZIP" -d /tmp/libxray
mkdir -p Vendor
cp -R /tmp/libxray/libxray-apple-cgo/LibXray.xcframework Vendor/

# ── 4. Libbox.xcframework (sing-box) — chỉ máy thật arm64, bỏ symbol cho nhẹ ──
(
  cd SingBoxGo
  go install golang.org/x/mobile/cmd/gomobile@latest
  export PATH="$(go env GOPATH)/bin:$PATH"
  gomobile init
  go get -tool golang.org/x/mobile/cmd/gobind
  go mod tidy
  gomobile bind -ldflags "-s -w" -target ios/arm64 -tags "with_quic" -o ../Vendor/Libbox.xcframework ./libbox
)
ls Vendor/Libbox.xcframework

# ── 5. Archive (bật compilation cache; workflow lưu cache giữa các lần chạy) ──
set +e
xcodebuild archive -archivePath "$archive_path" -scheme "$scheme" -project LiveContainer.xcodeproj \
  -sdk iphoneos -arch arm64 -configuration Release COMPILATION_CACHE_ENABLE_CACHING=YES 2>&1 \
  | tee archive-raw.log | xcpretty
code=${PIPESTATUS[0]}
set -e
if [ "$code" -ne 0 ]; then
  echo "=== RAW LINK ERRORS (undefined symbols) ==="
  grep -A 30 "Undefined symbols" archive-raw.log | head -60 || true
  echo "=== RAW ERRORS ==="
  grep "error:" archive-raw.log | head -30 || true
  exit "$code"
fi

# ── 6. Tweak kèm sẵn trong app ──
APP="$archive_path.xcarchive/Products/Applications/LiveContainer.app"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
CC=(clang -arch arm64 -isysroot "$SDK" -mios-version-min=14.0 -fobjc-arc -dynamiclib)
"${CC[@]}" -framework UIKit -framework Foundation -framework AVFoundation \
  -o "$APP/CZFKeepAlive.dylib" BundledTweaks/CZFKeepAlive.m
"${CC[@]}" -framework Foundation -framework Security \
  -o "$APP/CZFKeychainBridge.dylib" BundledTweaks/CZFKeychainBridge.m
"${CC[@]}" -framework Foundation -I litehook/src -I litehook/external/include \
  -o "$APP/CZFProxy.dylib" BundledTweaks/CZFProxy.m litehook/src/litehook.c
ls -la "$APP"/CZF*.dylib

# ── 7. Tạo IPA (thường + SideStore) ──
sh ci/build_github.sh
mv "$scheme.ipa" "$OUT_DIR/Zontainer_$VER.ipa"
mv "$scheme+SideStore.ipa" "$OUT_DIR/Zontainer_$VER+SideStore.ipa"
ls -lh "$OUT_DIR"
