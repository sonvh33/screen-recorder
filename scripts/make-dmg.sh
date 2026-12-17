#!/usr/bin/env bash
# Từ build/ScreenRec.app tạo build/ScreenRec.dmg (kèm lối tắt Applications) và build/ScreenRec.zip (cho install.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
test -d build/ScreenRec.app || { echo "Chưa có build/ScreenRec.app, chạy scripts/build-app.sh trước." >&2; exit 1; }
STAGE=build/dmg
rm -rf "$STAGE" build/ScreenRec.dmg build/ScreenRec.zip
mkdir -p "$STAGE"
cp -R build/ScreenRec.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname ScreenRec -srcfolder "$STAGE" -ov -format UDZO build/ScreenRec.dmg
(cd build && ditto -c -k --keepParent ScreenRec.app ScreenRec.zip)
rm -rf "$STAGE"
ls -lh build/ScreenRec.dmg build/ScreenRec.zip
