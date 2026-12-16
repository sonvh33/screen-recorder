#!/usr/bin/env bash
# Dựng build/ScreenRec.app và ký ad-hoc.
# Mặc định: release, universal (arm64 + x86_64). --debug: debug, chỉ kiến trúc của máy này.
set -euo pipefail
cd "$(dirname "$0")/.."
MODE=release
ARCHS=(arm64 x86_64)
if [[ "${1:-}" == "--debug" ]]; then
  MODE=debug
  ARCHS=("$(uname -m)")
fi
VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null || echo v0.1.0)}"
VERSION="${VERSION#v}"
APP=build/ScreenRec.app
BINS=()
for arch in "${ARCHS[@]}"; do
  TRIPLE="$arch-apple-macosx15.0"
  swift build -c "$MODE" --triple "$TRIPLE" --product ScreenRec
  BINS+=("$(swift build -c "$MODE" --triple "$TRIPLE" --show-bin-path)/ScreenRec")
done
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/ScreenRec" "${BINS[@]}"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "Đã dựng $APP $VERSION ($(lipo -archs "$APP/Contents/MacOS/ScreenRec"))"
