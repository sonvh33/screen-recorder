#!/usr/bin/env bash
# Tải LAME 3.100, chép phần mã hóa (libmp3lame) vào Sources/CLame và viết config.h.
set -euo pipefail
cd "$(dirname "$0")/.."
URL="https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz"
SHA="ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
curl -fsSL "$URL" -o "$WORK/lame.tar.gz"
echo "$SHA  $WORK/lame.tar.gz" | shasum -a 256 -c -
tar -xzf "$WORK/lame.tar.gz" -C "$WORK"
SRC="$WORK/lame-3.100"
DEST="Sources/CLame"
rm -rf "$DEST"
mkdir -p "$DEST/include"
cp "$SRC"/libmp3lame/*.c "$SRC"/libmp3lame/*.h "$DEST/"
cp "$SRC/include/lame.h" "$DEST/include/lame.h"
cp "$SRC/COPYING" "$DEST/COPYING"
cat > "$DEST/config.h" <<'EOF'
/* config.h viết tay cho ScreenRec: chỉ mã hóa, không asm, không giải mã. */
#ifndef SCREENREC_LAME_CONFIG_H
#define SCREENREC_LAME_CONFIG_H
#define STDC_HEADERS 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_STRINGS_H 1
#define HAVE_MEMORY_H 1
#define HAVE_LIMITS_H 1
#define HAVE_ERRNO_H 1
#define HAVE_FCNTL_H 1
#define HAVE_UNISTD_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_STAT_H 1
#define PROTOTYPES 1
#define USE_FAST_LOG 1
#define ieee754_float32_t float
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_FLOAT 4
#define SIZEOF_DOUBLE 8
#define SIZEOF_UNSIGNED_SHORT 2
#define SIZEOF_UNSIGNED_INT 4
#define SIZEOF_UNSIGNED_LONG 8
#endif
EOF
# fft.c include vector/lame_intrin.h vô điều kiện; ta không chép phần SSE nên đặt header rỗng.
mkdir -p "$DEST/vector"
cat > "$DEST/vector/lame_intrin.h" <<'EOF'
/* Stub cho ScreenRec: bản gốc chỉ khai báo hàm SSE, không dùng khi không định nghĩa HAVE_XMMINTRIN_H. */
#ifndef SCREENREC_LAME_INTRIN_H
#define SCREENREC_LAME_INTRIN_H
#endif
EOF
echo "Đã vendor LAME 3.100 vào $DEST"
