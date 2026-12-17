#!/usr/bin/env bash
# Cài ScreenRec từ GitHub Releases.
#   curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash
#   ... | bash -s -- --folder "$HOME/Movies/Hop"   # đặt sẵn thư mục lưu
#   ... | bash -s -- --uninstall                   # gỡ app, cài đặt và quyền của app (giữ nguyên các bản ghi)
set -euo pipefail

REPO="sonvh33/screen-recorder"
BUNDLE_ID="io.github.sonvh33.screenrec"
ZIP_URL="${SCREENREC_ZIP_URL:-https://github.com/$REPO/releases/latest/download/ScreenRec.zip}"
FOLDER=""
UNINSTALL=0
OPEN_APP=1

usage() {
  cat <<'USAGE'
Cài ScreenRec từ GitHub Releases.
  curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash
  ... | bash -s -- --folder "$HOME/Movies/Hop"   # đặt sẵn thư mục lưu
  ... | bash -s -- --uninstall                   # gỡ app, cài đặt và quyền của app (giữ nguyên các bản ghi)
Tùy chọn khác: --no-open (không mở app sau khi cài), -h/--help.
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --folder) FOLDER="${2:?Thiếu đường dẫn sau --folder}"; shift 2 ;;
    --uninstall) UNINSTALL=1; shift ;;
    --no-open) OPEN_APP=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Không hiểu tùy chọn: $1" >&2; exit 1 ;;
  esac
done

major="$(sw_vers -productVersion | cut -d. -f1)"
case "$major" in
  ''|*[!0-9]*) echo "Không đọc được phiên bản macOS ($(sw_vers -productVersion)). ScreenRec cần macOS 15 trở lên." >&2; exit 1 ;;
esac
if [ "$major" -lt 15 ]; then
  echo "ScreenRec cần macOS 15 trở lên. Máy này đang chạy macOS $(sw_vers -productVersion)." >&2
  exit 1
fi

if [ -n "${SCREENREC_DEST:-}" ]; then
  DEST="$SCREENREC_DEST"
elif [ -w /Applications ]; then
  DEST="/Applications"
else
  DEST="$HOME/Applications"
fi

if [ "$UNINSTALL" -eq 1 ]; then
  osascript -e 'quit app "ScreenRec"' >/dev/null 2>&1 || true
  for app in "/Applications/ScreenRec.app" "$HOME/Applications/ScreenRec.app" "$DEST/ScreenRec.app"; do
    if ! rm -rf "$app"; then
      echo "Không xóa được $app. Thử lại bằng sudo hoặc xóa thủ công." >&2
      exit 1
    fi
  done
  defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset Microphone "$BUNDLE_ID" >/dev/null 2>&1 || true
  echo "Đã gỡ ScreenRec cùng cài đặt và quyền của app. Các bản ghi trong thư mục lưu vẫn còn nguyên."
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "Đang tải ScreenRec..."
curl -fsSL "$ZIP_URL" -o "$TMP/ScreenRec.zip"
ditto -x -k "$TMP/ScreenRec.zip" "$TMP"
test -d "$TMP/ScreenRec.app" || { echo "File tải về không có ScreenRec.app." >&2; exit 1; }

osascript -e 'quit app "ScreenRec"' >/dev/null 2>&1 || true
mkdir -p "$DEST"
if [ -e "$DEST/ScreenRec.app" ]; then
  mv "$DEST/ScreenRec.app" "$TMP/ScreenRec.app.old" || { echo "Không thay được bản ScreenRec cũ trong $DEST." >&2; exit 1; }
fi
if ! mv "$TMP/ScreenRec.app" "$DEST/ScreenRec.app"; then
  if [ -e "$TMP/ScreenRec.app.old" ]; then mv "$TMP/ScreenRec.app.old" "$DEST/ScreenRec.app" || true; fi
  echo "Không cài được ScreenRec vào $DEST. Đã giữ nguyên bản cũ." >&2
  exit 1
fi
xattr -dr com.apple.quarantine "$DEST/ScreenRec.app" 2>/dev/null || true

if [ -n "$FOLDER" ]; then
  mkdir -p "$FOLDER"
  ABS="$(cd "$FOLDER" && pwd)"
  defaults write "$BUNDLE_ID" saveFolder "$ABS"
  echo "Thư mục lưu: $ABS"
fi

echo "Đã cài ScreenRec vào $DEST."
if [ "$OPEN_APP" -eq 1 ]; then open "$DEST/ScreenRec.app"; fi
