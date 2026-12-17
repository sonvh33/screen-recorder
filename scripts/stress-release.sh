#!/usr/bin/env bash
# Chạy các test stress ở cấu hình release (-O). Lỗi kiểu C1 (withoutActuallyEscaping + GCD) chỉ lộ ra khi tối ưu.
# Dùng: scripts/stress-release.sh [số lần đọc, mặc định 4000]
set -euo pipefail
cd "$(dirname "$0")/.."
export SCREENREC_STRESS=1
export SCREENREC_STRESS_READS="${1:-4000}"
exec scripts/test.sh -c release -Xswiftc -enable-testing --filter PCMReaderReleaseStressTests
