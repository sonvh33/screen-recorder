# ScreenRec: plan triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Mục tiêu:** App macOS ghi màn hình (cả màn hình hoặc một cửa sổ) kèm tiếng hệ thống và tiếng mic, bấm Dừng ra mp4 có tiếng trộn và tùy chọn 3 file mp3, cài lên Mac khác bằng dmg hoặc một lệnh Terminal.

**Kiến trúc:** Package SwiftPM gồm thư viện `ScreenRecCore` (toàn bộ logic, test được), app `ScreenRec` (AppKit + SwiftUI, chỉ giao diện) và C target `CLame` (LAME 3.100). Khi ghi, ScreenCaptureKit đẩy buffer qua `TimelineMapper` (tạm dừng, tắt mic) vào `IntermediateWriter` (file .mov phân mảnh, chống mất dữ liệu). Bấm Dừng thì `Finalizer` đọc file trung gian, ghép mp4 (hình giữ nguyên, tiếng trộn mã hóa AAC) rồi xuất mp3 bằng LAME.

**Công nghệ:** Swift 6.3 (tools 6.0, language mode 5), SwiftUI, AppKit, ScreenCaptureKit, AVFoundation, LAME 3.100 (C), Swift Testing, bash, GitHub Actions.

**Spec:** [docs/superpowers/specs/2026-12-16-screenrec-design.md](../specs/2026-12-16-screenrec-design.md). Giao diện, câu chữ và BR-01 đến BR-17 lấy từ prototype [docs/prototype/screenrec-prototype.html](../../prototype/screenrec-prototype.html). Người thực hiện đọc cả hai trước khi bắt đầu.

## Ràng buộc chung

- macOS 15.0 trở lên: `platforms: [.macOS(.v15)]`, `LSMinimumSystemVersion` 15.0. Binary universal `x86_64 arm64`.
- Bundle id `io.github.sonvh33.screenrec`. Repo GitHub `sonvh33/screen-recorder`, công khai.
- Không ffmpeg, không thư viện ngoài. Ngoại lệ duy nhất là LAME 3.100 vendored trong `Sources/CLame` (LGPL).
- Mọi câu chữ giao diện là tiếng Việt, đúng từng chữ prototype, và chỉ nằm trong `Sources/ScreenRecCore/Domain/Messages.swift` hoặc `Dialogs.swift`. View không tự viết câu thông báo.
- Kiểm thử bằng Swift Testing, chạy qua `scripts/test.sh` (máy dev chỉ có Command Line Tools, cần truyền đường dẫn Testing.framework; không có XCTest). Test cần bộ mã hóa H.264 dùng trait `.enabled(if: Env.hasVideoEncoder)` để tắt trên CI.
- Mọi target dùng `.swiftLanguageMode(.v5)` để callback của AVFoundation và ScreenCaptureKit không vướng lỗi Sendable của Swift 6.
- mp3: stereo, 48 kHz, CBR 192 kbps. mp4: H.264 + đúng 1 track tiếng AAC 48 kHz stereo 192 kbps.
- Tiêu chuẩn: rộng tối đa 1920 (không phóng to), 30 fps, 2,5 Mbps. Nét: kích thước gốc, 60 fps, `rộng × cao × fps × 0,025`, tối đa 16 Mbps. Bổ sung so với spec: mức Nét giới hạn rộng 4096 vì bộ mã hóa H.264 phần cứng không nhận khung lớn hơn (màn 5K, 6K).
- Ngưỡng ổ đĩa dùng đơn vị thập phân (1 GB = 1.000.000.000 byte): dưới 2 GB hỏi lại trước khi ghi, dưới 500 MB khi đang ghi thì dừng và lưu. Ước tính: Tiêu chuẩn 1,2 GB/giờ, Nét 4 GB/giờ.
- File trung gian: `<thư mục lưu>/.screenrec-tmp/<yyyyMMdd-HHmmss>/capture.mov` cùng `session.json`, phân mảnh 10 giây.
- Trong file trung gian, mọi tiếng đều được chuẩn hóa về Float32 48 kHz stereo xen kẽ trước khi mã hóa AAC (mic mono được nhân đôi kênh). Track tiếng thứ 0 là hệ thống, thứ 1 là mic.
- Không gửi thông báo của macOS. Thông báo chỉ hiện trong cửa sổ app.
- Commit sau mỗi task bằng message tiếng Anh dạng conventional commit, có dòng cuối `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Không push lên GitHub cho tới Task 25 và chỉ push khi user đồng ý.

## Bản đồ file

```
screen-recorder/
├── Package.swift
├── .gitignore
├── Sources/
│   ├── CLame/                         # LAME 3.100: *.c, *.h, config.h, include/lame.h, COPYING
│   ├── ScreenRecCore/
│   │   ├── ScreenRecCore.swift        # hằng số chung (bundle id)
│   │   ├── Domain/
│   │   │   ├── Quality.swift          # Quality, SourceKind: kích thước, fps, bitrate
│   │   │   ├── Format.swift           # định dạng giờ, GB, đường dẫn, ngày
│   │   │   ├── Messages.swift         # mọi câu chữ giao diện
│   │   │   ├── Dialogs.swift          # DialogKind, DialogChoice, DialogPresenting
│   │   │   ├── Settings.swift         # đọc/ghi UserDefaults
│   │   │   ├── OutputPlan.swift       # tên file, danh sách file đầu ra
│   │   │   └── DiskMath.swift         # ước tính, ngưỡng, DiskSpaceProviding, FolderCheck
│   │   ├── Recording/
│   │   │   ├── RecordingClock.swift   # đồng hồ hiển thị (trừ tạm dừng)
│   │   │   ├── TimelineMapper.swift   # thời gian gốc -> thời gian file, tạm dừng, tắt mic
│   │   │   ├── PCMBuffers.swift       # PCMFormat, AudioBufferFactory, AudioBufferReader
│   │   │   ├── AudioNormalizer.swift  # chuẩn hóa về 48 kHz stereo xen kẽ
│   │   │   ├── AudioCursor.swift      # đặt buffer liền mạch, lấp im lặng
│   │   │   ├── IntermediateWriter.swift
│   │   │   ├── RecoveryStore.swift    # SessionInfo, PendingRecording, MediaProbe
│   │   │   ├── CaptureEngine.swift    # protocol + ScreenCaptureEngine (SCStream)
│   │   │   └── RecordingSession.swift # engine -> mapper -> writer
│   │   ├── Finalize/
│   │   │   ├── LameEncoder.swift
│   │   │   ├── PCMReader.swift
│   │   │   ├── Mp4Composer.swift
│   │   │   ├── Mp3Exporter.swift
│   │   │   └── Finalizer.swift
│   │   ├── System/
│   │   │   ├── Permissions.swift
│   │   │   ├── SourceCatalog.swift    # DisplayItem, WindowItem, WindowFilter, DisplaySelection
│   │   │   └── MicCatalog.swift       # MicItem, MicSelection
│   │   └── App/
│   │       ├── AppEnvironment.swift
│   │       ├── AppModel.swift         # state machine, lựa chọn, BR-04
│   │       └── AppModel+Session.swift # ghi, dừng, tạo file, sự cố, khôi phục, thoát
│   └── ScreenRec/
│       ├── ScreenRecApp.swift         # @main, AppDelegate, NSWindow, menu, thoát
│       ├── AlertPresenter.swift       # NSAlert cho DialogPresenting
│       └── Views/
│           ├── RootView.swift
│           ├── Components.swift       # GroupedSection, ErrorLine, PathLink, màu
│           ├── SetupView.swift        # badge 1 đến 8
│           ├── MainFormView.swift     # badge 9 đến 20
│           ├── WindowPicker.swift     # badge 11
│           ├── RecordingView.swift    # badge 21 đến 24
│           ├── ProcessingView.swift   # badge 25
│           ├── SavedView.swift        # badge 26 đến 29
│           └── ToastView.swift        # badge 34
├── Tests/ScreenRecCoreTests/
│   ├── Support/{Env.swift, Synthetic.swift, Fakes.swift}
│   └── *Tests.swift
├── Resources/{Info.plist, AppIcon.icns}
├── scripts/{test.sh, vendor-lame.sh, build-app.sh, make-dmg.sh, make-icon.swift}
├── spikes/capture-spike.swift         # spike R1/R2, bỏ đi sau khi có kết quả
├── install.sh
├── .github/workflows/release.yml
├── LICENSE
└── README.md
```

## Thứ tự và điểm dừng

Task 1 đến 3 gỡ ba rủi ro lớn nhất của spec (R1 ghi mic, R3 build LAME, R5 build universal). Nếu Task 2 cho thấy ScreenCaptureKit không ghi được mic hoặc tự dừng stream khi rút micro, dừng lại báo user trước khi làm tiếp, vì cách xử lý BR-13 và kiến trúc ghi mic sẽ đổi. Task 4 đến 14 là logic thuần và xử lý file, test tự động được hết. Task 15 đến 18 nối với hệ thống và state machine. Task 19 đến 22 là đóng gói và giao diện. Task 23 đến 25 là phát hành và QA.

---

### Task 1: Khung SwiftPM, script test, kiểm tra build universal

**Files:**
- Create: `.gitignore`, `Package.swift`, `Sources/ScreenRecCore/ScreenRecCore.swift`, `Sources/ScreenRec/main.swift`, `Tests/ScreenRecCoreTests/SmokeTests.swift`, `Tests/ScreenRecCoreTests/Support/Env.swift`, `scripts/test.sh`

**Interfaces:**
- Produces: `ScreenRecCore.bundleID: String`; `Env.hasVideoEncoder: Bool` (dùng cho trait của test cần H.264); lệnh `scripts/test.sh [--filter X]`.

- [ ] **Step 1: Tạo .gitignore và Package.swift**

`.gitignore`:

```
.build/
build/
.swiftpm/
*.xcodeproj
.DS_Store
spikes/out/
```

`Package.swift`:

```swift
// swift-tools-version:6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "ScreenRec",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "ScreenRec", targets: ["ScreenRec"])],
    targets: [
        .target(name: "ScreenRecCore", swiftSettings: v5),
        .executableTarget(name: "ScreenRec", dependencies: ["ScreenRecCore"], swiftSettings: v5),
        .testTarget(name: "ScreenRecCoreTests", dependencies: ["ScreenRecCore"], swiftSettings: v5),
    ]
)
```

- [ ] **Step 2: Viết script test**

`scripts/test.sh`:

```bash
#!/usr/bin/env bash
# Chạy swift test. Máy chỉ có Command Line Tools thì phải chỉ đường tới Testing.framework.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
if [[ "$DEV" == *CommandLineTools* ]]; then
  F="$DEV/Library/Developer/Frameworks"
  L="$DEV/Library/Developer/usr/lib"
  exec swift test -Xswiftc -F"$F" -Xlinker -F"$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
else
  exec swift test "$@"
fi
```

Run: `chmod +x scripts/test.sh`

- [ ] **Step 3: Viết test thất bại**

`Tests/ScreenRecCoreTests/Support/Env.swift`:

```swift
import Foundation

enum Env {
    /// GitHub Actions đặt CI=true. Máy ảo CI không có bộ mã hóa H.264 phần cứng nên tắt các test ghi video.
    static let hasVideoEncoder = ProcessInfo.processInfo.environment["CI"] == nil
}

func approx(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool {
    abs(a - b) <= tolerance
}
```

`Tests/ScreenRecCoreTests/SmokeTests.swift`:

```swift
import Testing
@testable import ScreenRecCore

@Test func bundleIDIsStable() {
    #expect(ScreenRecCore.bundleID == "io.github.sonvh33.screenrec")
}
```

`Sources/ScreenRec/main.swift` (tạm thời, Task 20 thay bằng AppDelegate):

```swift
import ScreenRecCore

print("ScreenRec \(ScreenRecCore.bundleID)")
```

- [ ] **Step 4: Chạy test, thấy lỗi**

Run: `scripts/test.sh`
Expected: lỗi biên dịch, `ScreenRecCore` không có thành viên `bundleID` (thư mục `Sources/ScreenRecCore` còn trống nên SwiftPM có thể báo target không có file nguồn, cũng tính là thất bại).

- [ ] **Step 5: Viết mã tối thiểu**

`Sources/ScreenRecCore/ScreenRecCore.swift`:

```swift
public enum ScreenRecCore {
    public static let bundleID = "io.github.sonvh33.screenrec"
}
```

- [ ] **Step 6: Chạy test, thấy qua**

Run: `scripts/test.sh`
Expected: `✔ Test run with 1 test ... passed`.

- [ ] **Step 7: Kiểm tra build universal (R5)**

Run:

```bash
swift build -c release --triple arm64-apple-macosx15.0 --product ScreenRec
swift build -c release --triple x86_64-apple-macosx15.0 --product ScreenRec
lipo -create -output /tmp/screenrec-universal \
  "$(swift build -c release --triple arm64-apple-macosx15.0 --show-bin-path)/ScreenRec" \
  "$(swift build -c release --triple x86_64-apple-macosx15.0 --show-bin-path)/ScreenRec"
lipo -archs /tmp/screenrec-universal && rm /tmp/screenrec-universal
```

Expected: dòng cuối in `x86_64 arm64`. Nếu build x86_64 lỗi, ghi lại lỗi vào commit message và đi tiếp: phương án dự phòng của R5 là chỉ build universal trên GitHub Actions (Task 24).

- [ ] **Step 8: Commit**

Commit đầu tiên của repo, kèm spec, prototype và plan.

```bash
git add .gitignore Package.swift Sources Tests scripts/test.sh docs
git commit -m "chore: scaffold SwiftPM package and test runner" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: Spike ghi mic và tiếng hệ thống bằng ScreenCaptureKit (R1, R2)

Mã của task này là thử nghiệm, không vào app. Đầu ra là một file ghi kết quả.

**Files:**
- Create: `spikes/capture-spike.swift`, `docs/superpowers/spikes/2026-12-16-capture-spike.md`

**Interfaces:**
- Produces: kết luận cho Task 10, 16, 18: định dạng buffer mic (sample rate, số kênh, xen kẽ hay không), độ trễ, khoảng hở tối đa của tiếng hệ thống khi máy im lặng, hành vi khi rút micro.

- [ ] **Step 1: Viết script spike**

`spikes/capture-spike.swift`:

```swift
// Spike R1/R2, bỏ đi sau khi có kết quả. Chạy: swift spikes/capture-spike.swift 30
import AVFoundation
import CoreMedia
import Foundation
import ScreenCaptureKit

final class Probe: NSObject, SCStreamOutput, SCStreamDelegate {
    let start = CMClockGetTime(CMClockGetHostTimeClock()).seconds
    var first: [SCStreamOutputType: Double] = [:]
    var last: [SCStreamOutputType: Double] = [:]
    var count: [SCStreamOutputType: Int] = [:]
    var maxGap: [SCStreamOutputType: Double] = [:]
    let lock = NSLock()

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sb.isValid else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        lock.lock(); defer { lock.unlock() }
        if first[type] == nil {
            first[type] = pts
            print("first \(name(type)) t=\(fmt(pts - start)) lag=\(fmt(now - pts))")
            if type != .screen, let d = CMSampleBufferGetFormatDescription(sb),
               let a = CMAudioFormatDescriptionGetStreamBasicDescription(d)?.pointee {
                let interleaved = (a.mFormatFlags & kAudioFormatFlagIsNonInterleaved) == 0
                let isFloat = (a.mFormatFlags & kAudioFormatFlagIsFloat) != 0
                print("format \(name(type)): sr=\(a.mSampleRate) ch=\(a.mChannelsPerFrame) bits=\(a.mBitsPerChannel) float=\(isFloat) interleaved=\(interleaved) frames=\(CMSampleBufferGetNumSamples(sb))")
            }
        }
        if let l = last[type] { maxGap[type] = max(maxGap[type] ?? 0, pts - l) }
        last[type] = pts
        count[type, default: 0] += 1
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("STOPPED: \(error)")
    }

    func name(_ t: SCStreamOutputType) -> String {
        switch t {
        case .screen: return "screen"
        case .audio: return "audio"
        case .microphone: return "mic"
        @unknown default: return "?"
        }
    }

    func fmt(_ x: Double) -> String { String(format: "%.3f", x) }

    func report() {
        lock.lock(); defer { lock.unlock() }
        for t in [SCStreamOutputType.screen, .audio, .microphone] {
            print("\(name(t)): count=\(count[t] ?? 0) first=\(first[t].map { fmt($0 - start) } ?? "-") last=\(last[t].map { fmt($0 - start) } ?? "-") maxGap=\(maxGap[t].map(fmt) ?? "-")")
        }
    }
}

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "30") ?? 30
guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
    print("Tiến trình này chưa có quyền ghi màn hình. Cấp quyền trong System Settings rồi chạy lại.")
    exit(1)
}
let micOK = await AVCaptureDevice.requestAccess(for: .audio)
print("mic permission: \(micOK)")
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
guard let display = content.displays.first else { print("no display"); exit(1) }
let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
let cfg = SCStreamConfiguration()
cfg.width = 1920
cfg.height = Int(1920 * Double(display.height) / Double(display.width))
cfg.minimumFrameInterval = CMTime(value: 1, timescale: 30)
cfg.capturesAudio = true
cfg.excludesCurrentProcessAudio = true
cfg.sampleRate = 48_000
cfg.channelCount = 2
cfg.captureMicrophone = micOK
if let dev = AVCaptureDevice.default(for: .audio) {
    cfg.microphoneCaptureDeviceID = dev.uniqueID
    print("mic device: \(dev.localizedName)")
}
let probe = Probe()
let stream = SCStream(filter: filter, configuration: cfg, delegate: probe)
let queue = DispatchQueue(label: "spike")
try stream.addStreamOutput(probe, type: .screen, sampleHandlerQueue: queue)
try stream.addStreamOutput(probe, type: .audio, sampleHandlerQueue: queue)
if micOK { try stream.addStreamOutput(probe, type: .microphone, sampleHandlerQueue: queue) }
try await stream.startCapture()
print("Đang ghi \(Int(seconds)) giây: phát YouTube 10 giây, nói vào mic 10 giây, rồi để máy im lặng tới hết.")
try await Task.sleep(for: .seconds(seconds))
try await stream.stopCapture()
probe.report()
```

- [ ] **Step 2: Chạy lần 1 với micro tích hợp**

Run: `swift spikes/capture-spike.swift 30`
Làm theo câu hướng dẫn script in ra. Nếu macOS hỏi quyền ghi màn hình hoặc micro cho app đang chạy lệnh (Terminal hoặc Claude), nhờ user cấp quyền rồi chạy lại.
Expected: có dòng `format mic: ...`, `mic: count=` lớn hơn 0, `audio: maxGap=` cho biết tiếng hệ thống có ngừng gửi khi máy im lặng hay không.

- [ ] **Step 3: Chạy lần 2 với AirPods (hoặc micro USB) rồi rút ra giữa chừng**

Đặt AirPods làm thiết bị vào mặc định, run: `swift spikes/capture-spike.swift 30`, cất AirPods vào hộp ở giây thứ 10.
Expected: ghi lại stream có in `STOPPED:` không, buffer mic có ngừng không, sample rate mic của AirPods là bao nhiêu.

- [ ] **Step 4: Ghi kết quả và quyết định**

`docs/superpowers/spikes/2026-12-16-capture-spike.md` ghi: định dạng của `audio` và `mic` ở cả hai lần, lag của mic, `maxGap` của `audio`, có `STOPPED` khi rút micro không. Quyết định theo bảng:

| Kết quả | Việc làm tiếp |
|---|---|
| Mic có buffer, Float32, stream không dừng khi rút micro | Làm tiếp như plan. |
| Mic không phải Float32 | Sửa `AudioBufferReader.planes` ở Task 9 để đọc thêm Int16 (chia 32768). |
| Stream dừng (`STOPPED`) khi rút micro | Dừng plan, báo user: BR-13 yêu cầu ghi tiếp khi mic ngắt, cần quyết định giữa tự khởi động lại stream không có mic hoặc ghi mic bằng `AVCaptureSession` riêng. |
| Không có buffer mic | Dừng plan, báo user: chuyển sang phương án dự phòng của R1 (`AVCaptureSession`). |

- [ ] **Step 5: Commit**

```bash
git add spikes/capture-spike.swift docs/superpowers/spikes/2026-12-16-capture-spike.md
git commit -m "spike: probe ScreenCaptureKit system and mic audio" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3: Vendor LAME và LameEncoder (R3)

**Files:**
- Create: `scripts/vendor-lame.sh`, `Sources/CLame/**` (do script tạo), `Sources/ScreenRecCore/Finalize/LameEncoder.swift`, `Tests/ScreenRecCoreTests/LameEncoderTests.swift`
- Modify: `Package.swift`

**Interfaces:**
- Produces: `final class LameEncoder` với `init(sampleRate: Int32 = 48_000, channels: Int32 = 2, bitrateKbps: Int32 = 192) throws`, `func encode(interleaved: UnsafeBufferPointer<Float>) throws -> Data`, `func flush() throws -> Data`, `func lameTagFrame() -> Data`; `enum LameError: Error { case initFailed, encodeFailed(Int32) }`.

- [ ] **Step 1: Viết script vendor**

`scripts/vendor-lame.sh`:

```bash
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
echo "Đã vendor LAME 3.100 vào $DEST"
```

Run: `chmod +x scripts/vendor-lame.sh && scripts/vendor-lame.sh`
Expected: `...lame.tar.gz: OK` rồi `Đã vendor LAME 3.100 vào Sources/CLame`. Thư mục `libmp3lame/vector` (SSE) không được chép, có chủ ý.

- [ ] **Step 2: Thêm target CLame vào Package.swift**

Thay mảng `targets` trong `Package.swift` bằng:

```swift
    targets: [
        .target(
            name: "CLame",
            path: "Sources/CLame",
            exclude: ["COPYING"],
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("."),
                .unsafeFlags(["-w"]),
            ]
        ),
        .target(name: "ScreenRecCore", dependencies: ["CLame"], swiftSettings: v5),
        .executableTarget(name: "ScreenRec", dependencies: ["ScreenRecCore"], swiftSettings: v5),
        .testTarget(name: "ScreenRecCoreTests", dependencies: ["ScreenRecCore"], swiftSettings: v5),
    ]
```

Run: `swift build --target CLame`
Expected: `Build complete!`. Nếu lỗi kiểu `unknown type name 'uint32_t'` hoặc `implicit declaration`, mở `configure.in` trong tarball, tìm macro tương ứng và thêm `#define` vào phần `config.h` của `scripts/vendor-lame.sh`, chạy lại script. Ghi các macro đã thêm vào commit message.

- [ ] **Step 3: Viết test thất bại**

`Tests/ScreenRecCoreTests/LameEncoderTests.swift`:

```swift
import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Test func encodesThreeSecondsOfSineAtFortyEightKilohertz() throws {
    let encoder = try LameEncoder()
    let frames = 48_000 * 3
    var pcm = [Float](repeating: 0, count: frames * 2)
    for i in 0..<frames {
        let v = Float(sin(2 * Double.pi * 440 * Double(i) / 48_000) * 0.5)
        pcm[2 * i] = v
        pcm[2 * i + 1] = v
    }
    var data = try pcm.withUnsafeBufferPointer { try encoder.encode(interleaved: $0) }
    data += try encoder.flush()
    let tag = encoder.lameTagFrame()
    #expect(!tag.isEmpty)
    data.replaceSubrange(0..<tag.count, with: tag)

    let url = FileManager.default.temporaryDirectory.appendingPathComponent("lame-\(UUID()).mp3")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let file = try AVAudioFile(forReading: url)
    #expect(file.fileFormat.sampleRate == 48_000)
    #expect(file.fileFormat.channelCount == 2)
    let seconds = Double(file.length) / file.processingFormat.sampleRate
    #expect(abs(seconds - 3.0) < 0.05)
}
```

- [ ] **Step 4: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter LameEncoderTests`
Expected: lỗi biên dịch `cannot find 'LameEncoder' in scope`.

- [ ] **Step 5: Viết LameEncoder**

`Sources/ScreenRecCore/Finalize/LameEncoder.swift`:

```swift
import CLame
import Foundation

public enum LameError: Error, Equatable {
    case initFailed
    case encodeFailed(Int32)
}

/// Bọc LAME: mã hóa PCM Float32 xen kẽ thành mp3 CBR.
public final class LameEncoder {
    private let gf: OpaquePointer
    public let channels: Int

    public init(sampleRate: Int32 = 48_000, channels: Int32 = 2, bitrateKbps: Int32 = 192) throws {
        guard let gf = lame_init() else { throw LameError.initFailed }
        lame_set_in_samplerate(gf, sampleRate)
        lame_set_out_samplerate(gf, sampleRate)
        lame_set_num_channels(gf, channels)
        lame_set_mode(gf, channels == 1 ? MONO : JOINT_STEREO)
        lame_set_VBR(gf, vbr_off)
        lame_set_brate(gf, bitrateKbps)
        lame_set_quality(gf, 5)
        lame_set_write_id3tag_automatic(gf, 0)
        guard lame_init_params(gf) >= 0 else {
            lame_close(gf)
            throw LameError.initFailed
        }
        self.gf = gf
        self.channels = Int(channels)
    }

    deinit { lame_close(gf) }

    public func encode(interleaved samples: UnsafeBufferPointer<Float>) throws -> Data {
        let frames = samples.count / channels
        guard frames > 0 else { return Data() }
        let capacity = Int(1.25 * Double(frames)) + 7200
        var out = [UInt8](repeating: 0, count: capacity)
        let n = out.withUnsafeMutableBufferPointer { buf in
            lame_encode_buffer_interleaved_ieee_float(gf, samples.baseAddress, Int32(frames), buf.baseAddress, Int32(capacity))
        }
        guard n >= 0 else { throw LameError.encodeFailed(n) }
        return Data(out.prefix(Int(n)))
    }

    public func flush() throws -> Data {
        var out = [UInt8](repeating: 0, count: 7200)
        let n = out.withUnsafeMutableBufferPointer { lame_encode_flush(gf, $0.baseAddress, 7200) }
        guard n >= 0 else { throw LameError.encodeFailed(n) }
        return Data(out.prefix(Int(n)))
    }

    /// Khung Xing/LAME. Ghi đè lên đầu file sau khi flush để trình phát biết độ dài chính xác.
    public func lameTagFrame() -> Data {
        var out = [UInt8](repeating: 0, count: 2880)
        let n = out.withUnsafeMutableBufferPointer { lame_get_lametag_frame(gf, $0.baseAddress, 2880) }
        return Data(out.prefix(n))
    }
}
```

- [ ] **Step 6: Chạy test, thấy qua**

Run: `scripts/test.sh --filter LameEncoderTests`
Expected: PASS. Nếu độ dài lệch quá 50 ms, kiểm tra `lameTagFrame()` có rỗng không (khung tag cần `bWriteVbrTag` mặc định bật).

- [ ] **Step 7: Build universal có LAME**

Run: `swift build -c release --triple x86_64-apple-macosx15.0 --product ScreenRec`
Expected: `Build complete!`.

- [ ] **Step 8: Commit**

```bash
git add scripts/vendor-lame.sh Sources/CLame Package.swift Sources/ScreenRecCore/Finalize/LameEncoder.swift Tests/ScreenRecCoreTests/LameEncoderTests.swift
git commit -m "feat: vendor LAME 3.100 and add LameEncoder" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4: Hằng số miền: Quality, Format, Messages, Dialogs

**Files:**
- Create: `Sources/ScreenRecCore/Domain/Quality.swift`, `Sources/ScreenRecCore/Domain/Format.swift`, `Sources/ScreenRecCore/Domain/Messages.swift`, `Sources/ScreenRecCore/Domain/Dialogs.swift`, `Tests/ScreenRecCoreTests/DomainTests.swift`

**Interfaces:**
- Produces:
  - `enum Quality: String, Codable, CaseIterable { case standard, high }` với `title`, `detail`, `fps: Int`, `bytesPerHour: Double`, `outputSize(sourceWidth:sourceHeight:) -> (width: Int, height: Int)`, `videoBitrate(width:height:) -> Int`.
  - `enum SourceKind: String, Codable, CaseIterable { case display, window }` với `title`.
  - `enum Format` với `hms(_:) -> String`, `gigabytes(_: Int64) -> String`, `displayPath(_: URL, home:) -> String`, `recoveryDate(_: Date, timeZone:) -> String`, `fileSize(_: Int64) -> String`.
  - `enum Msg` chứa mọi câu chữ (xem code).
  - `enum DialogKind { case noScreenPermission, lowDisk(freeBytes: Int64), recovery(date: String, duration: String), confirmDeleteRecovery, quitWhileRecording }` với `title`, `message`, `primaryButton`, `secondaryButton`, `secondaryIsDestructive`; `enum DialogChoice { case primary, secondary }`; `@MainActor protocol DialogPresenting: AnyObject { func ask(_ kind: DialogKind) async -> DialogChoice }`. Nút primary là nút mặc định (phím Return).

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/DomainTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct QualityTests {
    @Test func standardScalesRetinaDownToWidth1920KeepingRatio() {
        let size = Quality.standard.outputSize(sourceWidth: 3024, sourceHeight: 1964)
        #expect(size.width == 1920)
        #expect(size.height == 1246)
    }

    @Test func standardNeverUpscalesSmallScreens() {
        let size = Quality.standard.outputSize(sourceWidth: 1280, sourceHeight: 800)
        #expect(size.width == 1280)
        #expect(size.height == 800)
    }

    @Test func highKeepsNativeSizeUpTo4096() {
        let retina = Quality.high.outputSize(sourceWidth: 3024, sourceHeight: 1964)
        #expect(retina.width == 3024 && retina.height == 1964)
        let fiveK = Quality.high.outputSize(sourceWidth: 5120, sourceHeight: 2880)
        #expect(fiveK.width == 4096 && fiveK.height == 2304)
    }

    @Test func oddSizesBecomeEven() {
        let size = Quality.high.outputSize(sourceWidth: 801, sourceHeight: 601)
        #expect(size.width == 800 && size.height == 600)
    }

    @Test func bitrates() {
        #expect(Quality.standard.videoBitrate(width: 1920, height: 1246) == 2_500_000)
        #expect(Quality.high.videoBitrate(width: 3024, height: 1964) == 8_909_280)
        #expect(Quality.high.videoBitrate(width: 4096, height: 4096) == 16_000_000)
    }

    @Test func titlesMatchPrototype() {
        #expect(Quality.standard.title == "Tiêu chuẩn")
        #expect(Quality.standard.detail == "1080p · 30 fps · nhẹ, hợp họp dài")
        #expect(Quality.high.title == "Nét")
        #expect(Quality.high.detail == "Độ phân giải gốc · 60 fps")
        #expect(SourceKind.display.title == "Toàn màn hình")
        #expect(SourceKind.window.title == "Một cửa sổ")
    }
}

@Suite struct FormatTests {
    @Test func hms() {
        #expect(Format.hms(0) == "00:00:00")
        #expect(Format.hms(2530.9) == "00:42:10")
        #expect(Format.hms(3 * 3600 + 5) == "03:00:05")
    }

    @Test func gigabytesUseVietnameseDecimalComma() {
        #expect(Format.gigabytes(16_400_000_000) == "16")
        #expect(Format.gigabytes(1_600_000_000) == "1,6")
        #expect(Format.gigabytes(1_690_000_000) == "1,6")
    }

    @Test func displayPathShortensHome() {
        let url = URL(fileURLWithPath: "/Users/me/Movies/ScreenRec")
        #expect(Format.displayPath(url, home: "/Users/me") == "~/Movies/ScreenRec")
        #expect(Format.displayPath(URL(fileURLWithPath: "/Volumes/Ext/Rec"), home: "/Users/me") == "/Volumes/Ext/Rec")
    }

    @Test func recoveryDate() {
        let utc = TimeZone(identifier: "UTC")!
        let date = Date(timeIntervalSince1970: 1_797_412_320) // 2026-12-16 09:12:00 UTC
        #expect(Format.recoveryDate(date, timeZone: utc) == "16/12/2026 09:12")
    }
}

@Suite struct MessageTests {
    @Test func exactCopyFromPrototype() {
        #expect(Msg.folderNotWritable == "Không ghi được vào thư mục này. Chọn thư mục khác.")
        #expect(Msg.pickWindow == "Chọn cửa sổ cần ghi.")
        #expect(Msg.tooShort == "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu.")
        #expect(Msg.finalizeFailed == "Không tạo được file mp4. Bản ghi gốc vẫn được giữ, mở lại ScreenRec để thử lại.")
        #expect(Msg.micLost == "Micro vừa bị ngắt. Video vẫn đang ghi, tiếng mic từ lúc này sẽ im lặng.")
        #expect(Msg.lowDisk(freeBytes: 1_600_000_000) == "Ổ đĩa chỉ còn 1,6 GB trống. Bản ghi dài có thể bị dừng giữa chừng. Vẫn ghi?")
        #expect(Msg.recovery(date: "16/12/2026 09:12", duration: "00:37:00") == "Lần trước ScreenRec bị tắt đột ngột khi đang ghi (16/12/2026 09:12, dài khoảng 00:37:00). Khôi phục phần đã ghi thành file?")
        #expect(Msg.recordingInfo(source: "Màn hình tích hợp", quality: .standard, mp3: true) == "Màn hình tích hợp · Tiêu chuẩn · mp3 bật")
        #expect(Msg.processingSubtitle(duration: 2530) == "Bản ghi dài 00:42:10. Đừng tắt máy trong lúc này.")
        #expect(Msg.savedSubtitle(duration: 2530, count: 4, folder: URL(fileURLWithPath: NSHomeDirectory() + "/Movies/ScreenRec")) == "Dài 00:42:10 · 4 file trong ~/Movies/ScreenRec")
    }

    @Test func dialogs() {
        #expect(DialogKind.noScreenPermission.title == "Chưa có quyền ghi màn hình")
        #expect(DialogKind.noScreenPermission.primaryButton == "Mở Settings")
        #expect(DialogKind.noScreenPermission.secondaryButton == "Để sau")
        #expect(DialogKind.lowDisk(freeBytes: 1_600_000_000).primaryButton == "Hủy")
        #expect(DialogKind.lowDisk(freeBytes: 1_600_000_000).secondaryButton == "Vẫn ghi")
        #expect(DialogKind.recovery(date: "d", duration: "t").primaryButton == "Khôi phục")
        #expect(DialogKind.recovery(date: "d", duration: "t").secondaryButton == "Xóa bản ghi dở")
        #expect(DialogKind.confirmDeleteRecovery.title == "Xóa vĩnh viễn bản ghi dở? Không hoàn tác được.")
        #expect(DialogKind.quitWhileRecording.title == "Đang ghi")
        #expect(DialogKind.quitWhileRecording.message == "Dừng và lưu bản ghi rồi thoát?")
        #expect(DialogKind.quitWhileRecording.primaryButton == "Tiếp tục ghi")
        #expect(DialogKind.quitWhileRecording.secondaryButton == "Dừng và thoát")
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter "QualityTests|FormatTests|MessageTests"`
Expected: lỗi biên dịch, chưa có `Quality`, `Format`, `Msg`, `DialogKind`.

- [ ] **Step 3: Viết Quality.swift**

`Sources/ScreenRecCore/Domain/Quality.swift`:

```swift
import Foundation

public enum Quality: String, Codable, CaseIterable, Sendable {
    case standard, high

    public var title: String { self == .standard ? "Tiêu chuẩn" : "Nét" }
    public var detail: String { self == .standard ? "1080p · 30 fps · nhẹ, hợp họp dài" : "Độ phân giải gốc · 60 fps" }
    public var fps: Int { self == .standard ? 30 : 60 }
    /// Dung lượng trung bình mỗi giờ, dùng cho dòng ước tính ở badge 19 (NFR-04).
    public var bytesPerHour: Double { self == .standard ? 1.2e9 : 4.0e9 }

    /// Bộ mã hóa H.264 phần cứng không nhận khung rộng hơn 4096.
    public static let maxH264Width = 4096

    public func outputSize(sourceWidth: Int, sourceHeight: Int) -> (width: Int, height: Int) {
        let limit = self == .standard ? 1920 : Quality.maxH264Width
        guard sourceWidth > limit else { return (Self.even(sourceWidth), Self.even(sourceHeight)) }
        let height = Double(sourceHeight) * Double(limit) / Double(sourceWidth)
        return (limit, Self.even(Int(height.rounded())))
    }

    public func videoBitrate(width: Int, height: Int) -> Int {
        switch self {
        case .standard: return 2_500_000
        case .high: return min(Int(Double(width * height * fps) * 0.025), 16_000_000)
        }
    }

    private static func even(_ v: Int) -> Int { max(2, v - v % 2) }
}

public enum SourceKind: String, Codable, CaseIterable, Sendable {
    case display, window
    public var title: String { self == .display ? "Toàn màn hình" : "Một cửa sổ" }
}
```

- [ ] **Step 4: Viết Format.swift**

`Sources/ScreenRecCore/Domain/Format.swift`:

```swift
import Foundation

public enum Format {
    public static func hms(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    /// Số GB thập phân, làm tròn xuống: từ 10 GB hiện số nguyên, dưới 10 GB hiện một chữ số sau dấu phẩy.
    public static func gigabytes(_ bytes: Int64) -> String {
        let gb = Double(max(0, bytes)) / 1e9
        if gb >= 10 { return String(Int(gb)) }
        let v = (gb * 10).rounded(.down) / 10
        return String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }

    public static func displayPath(_ url: URL, home: String = NSHomeDirectory()) -> String {
        let path = url.standardizedFileURL.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    public static func recoveryDate(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return f.string(from: date)
    }

    public static func fileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
```

- [ ] **Step 5: Viết Messages.swift**

`Sources/ScreenRecCore/Domain/Messages.swift`:

```swift
import Foundation

/// Mọi câu chữ giao diện. Câu có mã BR phải giữ đúng từng chữ prototype.
public enum Msg {
    public static let folderNotWritable = "Không ghi được vào thư mục này. Chọn thư mục khác." // BR-01
    public static let micPermissionMissing = "Chưa có quyền dùng micro. Bấm để mở System Settings." // BR-03
    public static let pickWindow = "Chọn cửa sổ cần ghi." // BR-05
    public static let tooShort = "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu." // BR-12
    public static let finalizeFailed = "Không tạo được file mp4. Bản ghi gốc vẫn được giữ, mở lại ScreenRec để thử lại." // BR-16
    /// Câu mới, prototype chưa có: stream không khởi động được vì lý do khác thiếu quyền hoặc mất nguồn.
    public static let startFailed = "Không bắt đầu ghi được. Thử lại hoặc mở lại ScreenRec."

    // BR-13
    public static let windowClosed = "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi."
    public static let displayGone = "Màn hình đang ghi đã bị ngắt nên ScreenRec đã dừng và lưu phần đã ghi."
    public static let micLost = "Micro vừa bị ngắt. Video vẫn đang ghi, tiếng mic từ lúc này sẽ im lặng."
    public static let diskFull = "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi."

    public static let micRecording = "Mic: đang thu tiếng"
    public static let micMuted = "Mic: đã tắt tiếng"

    public static func lowDisk(freeBytes: Int64) -> String {
        "Ổ đĩa chỉ còn \(Format.gigabytes(freeBytes)) GB trống. Bản ghi dài có thể bị dừng giữa chừng. Vẫn ghi?"
    }

    public static func recovery(date: String, duration: String) -> String {
        "Lần trước ScreenRec bị tắt đột ngột khi đang ghi (\(date), dài khoảng \(duration)). Khôi phục phần đã ghi thành file?"
    }

    public static func processingSubtitle(duration: Double) -> String {
        "Bản ghi dài \(Format.hms(duration)). Đừng tắt máy trong lúc này."
    }

    public static func savedSubtitle(duration: Double, count: Int, folder: URL) -> String {
        "Dài \(Format.hms(duration)) · \(count) file trong \(Format.displayPath(folder))"
    }

    public static func recordingInfo(source: String, quality: Quality, mp3: Bool) -> String {
        "\(source) · \(quality.title) · mp3 \(mp3 ? "bật" : "tắt")"
    }
}
```

- [ ] **Step 6: Viết Dialogs.swift**

`Sources/ScreenRecCore/Domain/Dialogs.swift`:

```swift
import Foundation

public enum DialogKind: Equatable, Sendable {
    case noScreenPermission
    case lowDisk(freeBytes: Int64)
    case recovery(date: String, duration: String)
    case confirmDeleteRecovery
    case quitWhileRecording

    public var title: String {
        switch self {
        case .noScreenPermission: return "Chưa có quyền ghi màn hình"
        case .lowDisk: return "Ổ đĩa sắp đầy"
        case .recovery: return "Còn bản ghi dở từ lần trước"
        case .confirmDeleteRecovery: return "Xóa vĩnh viễn bản ghi dở? Không hoàn tác được."
        case .quitWhileRecording: return "Đang ghi"
        }
    }

    public var message: String {
        switch self {
        case .noScreenPermission: return "ScreenRec chưa được cấp quyền ghi màn hình. Mở System Settings để cấp quyền, sau đó mở lại app."
        case .lowDisk(let bytes): return Msg.lowDisk(freeBytes: bytes)
        case .recovery(let date, let duration): return Msg.recovery(date: date, duration: duration)
        case .confirmDeleteRecovery: return ""
        case .quitWhileRecording: return "Dừng và lưu bản ghi rồi thoát?"
        }
    }

    /// Nút mặc định, nhận phím Return.
    public var primaryButton: String {
        switch self {
        case .noScreenPermission: return "Mở Settings"
        case .lowDisk: return "Hủy"
        case .recovery: return "Khôi phục"
        case .confirmDeleteRecovery: return "Hủy"
        case .quitWhileRecording: return "Tiếp tục ghi"
        }
    }

    public var secondaryButton: String {
        switch self {
        case .noScreenPermission: return "Để sau"
        case .lowDisk: return "Vẫn ghi"
        case .recovery: return "Xóa bản ghi dở"
        case .confirmDeleteRecovery: return "Xóa"
        case .quitWhileRecording: return "Dừng và thoát"
        }
    }

    public var secondaryIsDestructive: Bool {
        switch self {
        case .recovery, .confirmDeleteRecovery: return true
        default: return false
        }
    }
}

public enum DialogChoice: Sendable { case primary, secondary }

@MainActor
public protocol DialogPresenting: AnyObject {
    func ask(_ kind: DialogKind) async -> DialogChoice
}
```

- [ ] **Step 7: Chạy test, thấy qua**

Run: `scripts/test.sh --filter "QualityTests|FormatTests|MessageTests"`
Expected: PASS hết.

- [ ] **Step 8: Commit**

```bash
git add Sources/ScreenRecCore/Domain Tests/ScreenRecCoreTests/DomainTests.swift
git commit -m "feat: add quality presets, formatting and UI copy" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5: Settings

**Files:**
- Create: `Sources/ScreenRecCore/Domain/Settings.swift`, `Tests/ScreenRecCoreTests/SettingsTests.swift`

**Interfaces:**
- Consumes: `Quality`, `SourceKind` (Task 4).
- Produces: `final class Settings` với `init(defaults: UserDefaults)`, `static let defaultFolder: URL`, thuộc tính đọc/ghi: `isSetUp: Bool`, `saveFolder: URL`, `sourceKind: SourceKind`, `quality: Quality`, `showsCursor: Bool`, `micEnabled: Bool`, `exportMp3: Bool`, `micDeviceID: String?`, `displayID: UInt32?`, `screenPermissionRequested: Bool`. Khóa `saveFolder` lưu chuỗi đường dẫn (lệnh cài ghi bằng `defaults write io.github.sonvh33.screenrec saveFolder <path>`).

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/SettingsTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct SettingsTests {
    let defaults: UserDefaults
    let settings: Settings

    init() {
        defaults = UserDefaults(suiteName: "screenrec-test-\(UUID().uuidString)")!
        settings = Settings(defaults: defaults)
    }

    @Test func defaultsMatchUIDescription() {
        #expect(settings.isSetUp == false)
        #expect(settings.saveFolder.path == NSHomeDirectory() + "/Movies/ScreenRec")
        #expect(settings.sourceKind == .display)
        #expect(settings.quality == .standard)
        #expect(settings.showsCursor == true)
        #expect(settings.micEnabled == true)
        #expect(settings.exportMp3 == true)
        #expect(settings.micDeviceID == nil)
        #expect(settings.displayID == nil)
        #expect(settings.screenPermissionRequested == false)
    }

    @Test func valuesRoundTrip() {
        settings.isSetUp = true
        settings.saveFolder = URL(fileURLWithPath: "/tmp/rec", isDirectory: true)
        settings.sourceKind = .window
        settings.quality = .high
        settings.showsCursor = false
        settings.micEnabled = false
        settings.exportMp3 = false
        settings.micDeviceID = "BuiltInMicrophoneDevice"
        settings.displayID = 2

        let reread = Settings(defaults: defaults)
        #expect(reread.isSetUp)
        #expect(reread.saveFolder.path == "/tmp/rec")
        #expect(reread.sourceKind == .window)
        #expect(reread.quality == .high)
        #expect(reread.showsCursor == false)
        #expect(reread.micEnabled == false)
        #expect(reread.exportMp3 == false)
        #expect(reread.micDeviceID == "BuiltInMicrophoneDevice")
        #expect(reread.displayID == 2)

        reread.micDeviceID = nil
        reread.displayID = nil
        #expect(Settings(defaults: defaults).micDeviceID == nil)
        #expect(Settings(defaults: defaults).displayID == nil)
    }

    @Test func installerWrittenFolderWithTildeIsExpanded() {
        defaults.set("~/Desktop/Hop", forKey: "saveFolder")
        #expect(settings.saveFolder.path == NSHomeDirectory() + "/Desktop/Hop")
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter SettingsTests`
Expected: lỗi biên dịch `cannot find 'Settings' in scope`.

- [ ] **Step 3: Viết Settings**

`Sources/ScreenRecCore/Domain/Settings.swift`:

```swift
import Foundation

/// Lựa chọn của người dùng, nhớ cho lần sau (FR-15).
public final class Settings {
    public static let defaultFolder = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        .appendingPathComponent("Movies/ScreenRec", isDirectory: true)

    enum Key {
        static let isSetUp = "isSetUp"
        static let saveFolder = "saveFolder"
        static let sourceKind = "sourceKind"
        static let quality = "quality"
        static let showsCursor = "showsCursor"
        static let micEnabled = "micEnabled"
        static let exportMp3 = "exportMp3"
        static let micDeviceID = "micDeviceID"
        static let displayID = "displayID"
        static let screenPermissionRequested = "screenPermissionRequested"
    }

    private let d: UserDefaults

    public init(defaults: UserDefaults) { d = defaults }

    public var isSetUp: Bool {
        get { d.bool(forKey: Key.isSetUp) }
        set { d.set(newValue, forKey: Key.isSetUp) }
    }

    public var saveFolder: URL {
        get {
            guard let path = d.string(forKey: Key.saveFolder), !path.isEmpty else { return Settings.defaultFolder }
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        set { d.set(newValue.path, forKey: Key.saveFolder) }
    }

    public var sourceKind: SourceKind {
        get { SourceKind(rawValue: d.string(forKey: Key.sourceKind) ?? "") ?? .display }
        set { d.set(newValue.rawValue, forKey: Key.sourceKind) }
    }

    public var quality: Quality {
        get { Quality(rawValue: d.string(forKey: Key.quality) ?? "") ?? .standard }
        set { d.set(newValue.rawValue, forKey: Key.quality) }
    }

    public var showsCursor: Bool {
        get { d.object(forKey: Key.showsCursor) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.showsCursor) }
    }

    public var micEnabled: Bool {
        get { d.object(forKey: Key.micEnabled) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.micEnabled) }
    }

    public var exportMp3: Bool {
        get { d.object(forKey: Key.exportMp3) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.exportMp3) }
    }

    public var micDeviceID: String? {
        get { d.string(forKey: Key.micDeviceID) }
        set {
            if let newValue { d.set(newValue, forKey: Key.micDeviceID) } else { d.removeObject(forKey: Key.micDeviceID) }
        }
    }

    public var displayID: UInt32? {
        get { (d.object(forKey: Key.displayID) as? NSNumber)?.uint32Value }
        set {
            if let newValue { d.set(NSNumber(value: newValue), forKey: Key.displayID) } else { d.removeObject(forKey: Key.displayID) }
        }
    }

    public var screenPermissionRequested: Bool {
        get { d.bool(forKey: Key.screenPermissionRequested) }
        set { d.set(newValue, forKey: Key.screenPermissionRequested) }
    }
}
```

- [ ] **Step 4: Chạy test, thấy qua**

Run: `scripts/test.sh --filter SettingsTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/ScreenRecCore/Domain/Settings.swift Tests/ScreenRecCoreTests/SettingsTests.swift
git commit -m "feat: persist user choices in Settings" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6: OutputPlan (tên file và danh sách file đầu ra)

**Files:**
- Create: `Sources/ScreenRecCore/Domain/OutputPlan.swift`, `Tests/ScreenRecCoreTests/OutputPlanTests.swift`

**Interfaces:**
- Produces:
  - `enum OutputKind: String, CaseIterable, Codable { case mp4, mp3Mix, mp3System, mp3Mic }` với `suffix`, `fileExtension`, `badge` ("MP4"/"MP3"), `stepTitle` (dòng trong danh sách bước), `progressTitle` (tên bước đang làm), `audioTracks: [Int]?` (nil = mọi track).
  - `struct OutputFile: Equatable { let kind: OutputKind; let url: URL }`.
  - `enum OutputPlan` với `baseName(startedAt:timeZone:) -> String`, `kinds(exportMp3:hasMic:) -> [OutputKind]`, `make(baseName:folder:exportMp3:hasMic:exists:) -> [OutputFile]`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/OutputPlanTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct OutputPlanTests {
    let folder = URL(fileURLWithPath: "/tmp/out", isDirectory: true)

    @Test func baseNameUsesStartTime() {
        let utc = TimeZone(identifier: "UTC")!
        let date = Date(timeIntervalSince1970: 1_797_431_405) // 2026-12-16 14:30:05 UTC
        #expect(OutputPlan.baseName(startedAt: date, timeZone: utc) == "ScreenRec 2026-12-16 14-30-05")
    }

    @Test func fullPlanWithMic() {
        let files = OutputPlan.make(baseName: "ScreenRec 2026-12-16 14-30-05", folder: folder, exportMp3: true, hasMic: true) { _ in false }
        #expect(files.map(\.url.lastPathComponent) == [
            "ScreenRec 2026-12-16 14-30-05.mp4",
            "ScreenRec 2026-12-16 14-30-05 - tieng-tron.mp3",
            "ScreenRec 2026-12-16 14-30-05 - tieng-he-thong.mp3",
            "ScreenRec 2026-12-16 14-30-05 - tieng-mic.mp3",
        ])
        #expect(files.allSatisfy { $0.url.deletingLastPathComponent().path == "/tmp/out" })
    }

    @Test func withoutMicOnlySystemMp3() {
        let kinds = OutputPlan.kinds(exportMp3: true, hasMic: false)
        #expect(kinds == [.mp4, .mp3System])
    }

    @Test func mp3OffOnlyMp4() {
        #expect(OutputPlan.kinds(exportMp3: false, hasMic: true) == [.mp4])
    }

    @Test func collisionAddsNumberToWholeGroup() {
        let taken: Set<String> = ["/tmp/out/A.mp4", "/tmp/out/A (2) - tieng-he-thong.mp3"]
        let files = OutputPlan.make(baseName: "A", folder: folder, exportMp3: true, hasMic: false) { taken.contains($0.path) }
        #expect(files.map(\.url.lastPathComponent) == ["A (3).mp4", "A (3) - tieng-he-thong.mp3"])
    }

    @Test func trackMapping() {
        #expect(OutputKind.mp4.audioTracks == nil)
        #expect(OutputKind.mp3Mix.audioTracks == [0, 1])
        #expect(OutputKind.mp3System.audioTracks == [0])
        #expect(OutputKind.mp3Mic.audioTracks == [1])
    }

    @Test func titles() {
        #expect(OutputKind.mp4.stepTitle == "Video mp4 kèm tiếng trộn")
        #expect(OutputKind.mp3Mix.stepTitle == "tieng-tron.mp3")
        #expect(OutputKind.mp4.progressTitle == "Tạo video mp4")
        #expect(OutputKind.mp3Mic.progressTitle == "Tạo tieng-mic.mp3")
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter OutputPlanTests`
Expected: lỗi biên dịch `cannot find 'OutputPlan' in scope`.

- [ ] **Step 3: Viết OutputPlan**

`Sources/ScreenRecCore/Domain/OutputPlan.swift`:

```swift
import Foundation

public enum OutputKind: String, CaseIterable, Codable, Sendable {
    case mp4, mp3Mix, mp3System, mp3Mic

    /// Hậu tố tên file theo BR-09.
    public var suffix: String {
        switch self {
        case .mp4: return ""
        case .mp3Mix: return " - tieng-tron"
        case .mp3System: return " - tieng-he-thong"
        case .mp3Mic: return " - tieng-mic"
        }
    }

    public var fileExtension: String { self == .mp4 ? "mp4" : "mp3" }
    public var badge: String { self == .mp4 ? "MP4" : "MP3" }

    /// Dòng trong danh sách bước ở màn Đang tạo file (badge 25).
    public var stepTitle: String {
        self == .mp4 ? "Video mp4 kèm tiếng trộn" : String(suffix.dropFirst(3)) + ".mp3"
    }

    /// Tên bước đang làm, hiện cạnh thanh tiến trình.
    public var progressTitle: String {
        self == .mp4 ? "Tạo video mp4" : "Tạo " + stepTitle
    }

    /// Chỉ số track tiếng trong file trung gian: 0 là hệ thống, 1 là mic. nil là trộn mọi track.
    public var audioTracks: [Int]? {
        switch self {
        case .mp4: return nil
        case .mp3Mix: return [0, 1]
        case .mp3System: return [0]
        case .mp3Mic: return [1]
        }
    }
}

public struct OutputFile: Equatable, Sendable {
    public let kind: OutputKind
    public let url: URL
}

public enum OutputPlan {
    public static func baseName(startedAt: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "ScreenRec " + f.string(from: startedAt)
    }

    /// BR-10: tắt mp3 thì chỉ mp4; không mic thì chỉ thêm mp3 hệ thống.
    public static func kinds(exportMp3: Bool, hasMic: Bool) -> [OutputKind] {
        guard exportMp3 else { return [.mp4] }
        return hasMic ? [.mp4, .mp3Mix, .mp3System, .mp3Mic] : [.mp4, .mp3System]
    }

    /// Trùng tên ở bất kỳ file nào thì cả nhóm cùng thêm (2), (3)... để các file của một lần ghi đi liền nhau.
    public static func make(
        baseName: String,
        folder: URL,
        exportMp3: Bool,
        hasMic: Bool,
        exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> [OutputFile] {
        let kinds = kinds(exportMp3: exportMp3, hasMic: hasMic)
        var n = 1
        while true {
            let base = n == 1 ? baseName : "\(baseName) (\(n))"
            let files = kinds.map {
                OutputFile(kind: $0, url: folder.appendingPathComponent(base + $0.suffix).appendingPathExtension($0.fileExtension))
            }
            if !files.contains(where: { exists($0.url) }) { return files }
            n += 1
        }
    }
}
```

- [ ] **Step 4: Chạy test, thấy qua**

Run: `scripts/test.sh --filter OutputPlanTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/ScreenRecCore/Domain/OutputPlan.swift Tests/ScreenRecCoreTests/OutputPlanTests.swift
git commit -m "feat: plan output file names per BR-09 and BR-10" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7: DiskMath, DiskSpace, FolderCheck

**Files:**
- Create: `Sources/ScreenRecCore/Domain/DiskMath.swift`, `Tests/ScreenRecCoreTests/DiskMathTests.swift`

**Interfaces:**
- Consumes: `Quality`, `Format` (Task 4).
- Produces: `enum DiskMath` với `confirmBelow`, `stopBelow`, `hours(freeBytes:quality:)`, `needsConfirm(freeBytes:)`, `mustStop(freeBytes:)`, `freeLine(freeBytes:quality:) -> String`; `protocol DiskSpaceProviding { func freeBytes(at: URL) -> Int64? }`; `struct SystemDiskSpace: DiskSpaceProviding`; `enum FolderCheck { static func ensureWritable(_: URL) -> Bool }`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/DiskMathTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct DiskMathTests {
    @Test func freeLineMatchesPrototype() {
        #expect(DiskMath.freeLine(freeBytes: 16_000_000_000, quality: .standard) == "Còn 16 GB trống · khoảng 13 giờ ở mức Tiêu chuẩn")
        #expect(DiskMath.freeLine(freeBytes: 16_000_000_000, quality: .high) == "Còn 16 GB trống · khoảng 4 giờ ở mức Nét")
    }

    @Test func underOneHourShowsMinutes() {
        #expect(DiskMath.freeLine(freeBytes: 800_000_000, quality: .standard) == "Còn 0,8 GB trống · khoảng 40 phút ở mức Tiêu chuẩn")
    }

    @Test func thresholds() {
        #expect(DiskMath.needsConfirm(freeBytes: 1_999_999_999))
        #expect(!DiskMath.needsConfirm(freeBytes: 2_000_000_000))
        #expect(DiskMath.mustStop(freeBytes: 499_999_999))
        #expect(!DiskMath.mustStop(freeBytes: 500_000_000))
    }

    @Test func systemDiskSpaceReadsExistingAncestor() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID())/deeper")
        let bytes = SystemDiskSpace().freeBytes(at: missing)
        #expect((bytes ?? 0) > 0)
    }

    @Test func folderCheck() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID())/sub")
        defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent()) }
        #expect(FolderCheck.ensureWritable(dir))
        #expect(FileManager.default.fileExists(atPath: dir.path))
        #expect(!FolderCheck.ensureWritable(URL(fileURLWithPath: "/System/ScreenRecTest")))
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter DiskMathTests`
Expected: lỗi biên dịch `cannot find 'DiskMath' in scope`.

- [ ] **Step 3: Viết DiskMath.swift**

`Sources/ScreenRecCore/Domain/DiskMath.swift`:

```swift
import Foundation

public enum DiskMath {
    /// Dưới mức này thì hỏi lại trước khi ghi (BR-04).
    public static let confirmBelow: Int64 = 2_000_000_000
    /// Dưới mức này khi đang ghi thì dừng và lưu (BR-13).
    public static let stopBelow: Int64 = 500_000_000

    public static func hours(freeBytes: Int64, quality: Quality) -> Double {
        Double(max(0, freeBytes)) / quality.bytesPerHour
    }

    public static func needsConfirm(freeBytes: Int64) -> Bool { freeBytes < confirmBelow }
    public static func mustStop(freeBytes: Int64) -> Bool { freeBytes < stopBelow }

    /// Badge 19: "Còn {x} GB trống · khoảng {y} giờ ở mức {chất lượng}".
    public static func freeLine(freeBytes: Int64, quality: Quality) -> String {
        let h = hours(freeBytes: freeBytes, quality: quality)
        let duration = h >= 1 ? "\(Int(h)) giờ" : "\(Int(h * 60)) phút"
        return "Còn \(Format.gigabytes(freeBytes)) GB trống · khoảng \(duration) ở mức \(quality.title)"
    }
}

public protocol DiskSpaceProviding {
    func freeBytes(at url: URL) -> Int64?
}

public struct SystemDiskSpace: DiskSpaceProviding {
    public init() {}

    /// Đọc dung lượng của ổ chứa `url`. Thư mục chưa tồn tại thì đi ngược lên thư mục cha gần nhất.
    public func freeBytes(at url: URL) -> Int64? {
        var probe = url.standardizedFileURL
        while !FileManager.default.fileExists(atPath: probe.path) && probe.path != "/" {
            probe.deleteLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}

public enum FolderCheck {
    /// BR-01: tự tạo thư mục nếu chưa có, rồi kiểm tra ghi được.
    public static func ensureWritable(_ url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            return false
        }
        return FileManager.default.isWritableFile(atPath: url.path)
    }
}
```

- [ ] **Step 4: Chạy test, thấy qua**

Run: `scripts/test.sh --filter DiskMathTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/ScreenRecCore/Domain/DiskMath.swift Tests/ScreenRecCoreTests/DiskMathTests.swift
git commit -m "feat: estimate recording time and check save folder" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8: RecordingClock và TimelineMapper

**Files:**
- Create: `Sources/ScreenRecCore/Recording/RecordingClock.swift`, `Sources/ScreenRecCore/Recording/TimelineMapper.swift`, `Tests/ScreenRecCoreTests/TimelineTests.swift`

**Interfaces:**
- Produces:
  - `struct RecordingClock` với `start(at:)`, `pause(at:)`, `resume(at:)`, `elapsed(at:) -> TimeInterval`, `isPaused`.
  - `enum MediaTrack: Hashable { case video, system, mic }`.
  - `enum MapDecision: Equatable { case drop; case write(fileTime: Double, silence: Bool) }`.
  - `final class TimelineMapper` với `init(hasMic: Bool)`, `audioTracks: [MediaTrack]`, `pause(at host: Double)`, `resume(at host: Double)`, `setMicMuted(_:)`, `map(_ track: MediaTrack, hostTime: Double) -> MapDecision`, `isPaused`.
- Ghi chú: spec giao việc lấp khoảng trống cho TimelineMapper. Plan tách phần đó sang `AudioCursor` (Task 10) vì nó cần đếm theo mẫu tiếng. TimelineMapper chỉ lo gốc thời gian, tạm dừng và tắt mic.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/TimelineTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct RecordingClockTests {
    let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func countsOnlyRecordedTime() {
        var clock = RecordingClock()
        clock.start(at: t0)
        #expect(clock.elapsed(at: t0.addingTimeInterval(5)) == 5)
        clock.pause(at: t0.addingTimeInterval(5))
        #expect(clock.isPaused)
        #expect(clock.elapsed(at: t0.addingTimeInterval(30)) == 5)
        clock.resume(at: t0.addingTimeInterval(30))
        #expect(clock.elapsed(at: t0.addingTimeInterval(32)) == 7)
    }

    @Test func notStartedIsZero() {
        #expect(RecordingClock().elapsed(at: t0) == 0)
    }
}

@Suite struct TimelineMapperTests {
    func time(_ d: MapDecision) -> Double? {
        if case let .write(t, _) = d { return t }
        return nil
    }

    @Test func firstVideoFrameIsTimeZero() {
        let m = TimelineMapper(hasMic: false)
        #expect(time(m.map(.video, hostTime: 100)) == 0)
        #expect(approx(time(m.map(.system, hostTime: 100.5))!, 0.5))
    }

    @Test func audioBeforeFirstVideoIsDropped() {
        let m = TimelineMapper(hasMic: true)
        #expect(m.map(.system, hostTime: 99.9) == .drop)
        #expect(m.map(.mic, hostTime: 99.9) == .drop)
    }

    @Test func pauseOnceRemovesTheGap() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102)
        #expect(m.isPaused)
        #expect(m.map(.video, hostTime: 102.5) == .drop)
        #expect(m.map(.system, hostTime: 103) == .drop)
        m.resume(at: 105)
        #expect(approx(time(m.map(.video, hostTime: 105.2))!, 2.2))
    }

    @Test func manyPausesAddUp() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102); m.resume(at: 105)
        m.pause(at: 110); m.resume(at: 111)
        #expect(approx(time(m.map(.video, hostTime: 112))!, 8))
    }

    @Test func lateBufferFromBeforePauseKeepsItsTime() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102); m.resume(at: 105)
        #expect(approx(time(m.map(.system, hostTime: 101.9))!, 1.9))
        #expect(m.map(.system, hostTime: 104) == .drop)
    }

    @Test func pauseRightAfterStartBeforeAnyFrame() {
        let m = TimelineMapper(hasMic: false)
        m.pause(at: 99)
        #expect(m.map(.video, hostTime: 99.5) == .drop)
        m.resume(at: 100)
        #expect(time(m.map(.video, hostTime: 100.2)) == 0)
    }

    @Test func sameOffsetForEveryTrack() {
        let m = TimelineMapper(hasMic: true)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 101); m.resume(at: 104)
        let v = time(m.map(.video, hostTime: 106))!
        let s = time(m.map(.system, hostTime: 106))!
        let k = time(m.map(.mic, hostTime: 106))!
        #expect(approx(v, 3) && approx(s, 3) && approx(k, 3))
    }

    @Test func mutedMicBecomesSilenceOnlyOnMicTrack() {
        let m = TimelineMapper(hasMic: true)
        _ = m.map(.video, hostTime: 100)
        m.setMicMuted(true)
        if case let .write(_, silence) = m.map(.mic, hostTime: 100.2) { #expect(silence) } else { Issue.record("mic dropped") }
        if case let .write(_, silence) = m.map(.system, hostTime: 100.2) { #expect(!silence) } else { Issue.record("system dropped") }
        m.setMicMuted(false)
        if case let .write(_, silence) = m.map(.mic, hostTime: 100.3) { #expect(!silence) } else { Issue.record("mic dropped") }
    }

    @Test func micIgnoredWhenNotRecordingMic() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        #expect(m.map(.mic, hostTime: 100.1) == .drop)
        #expect(m.audioTracks == [.system])
    }

    @Test func videoMustMoveForward() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        _ = m.map(.video, hostTime: 100.1)
        #expect(m.map(.video, hostTime: 100.05) == .drop)
    }
}
```


- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter "RecordingClockTests|TimelineMapperTests"`
Expected: lỗi biên dịch, chưa có `RecordingClock`, `TimelineMapper`.

- [ ] **Step 3: Viết RecordingClock.swift**

`Sources/ScreenRecCore/Recording/RecordingClock.swift`:

```swift
import Foundation

/// Đồng hồ ở badge 21: chỉ đếm thời gian thực sự được ghi (BR-07), dùng cả cho BR-12.
public struct RecordingClock: Sendable {
    private var startedAt: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0

    public init() {}

    public var isPaused: Bool { pausedAt != nil }

    public mutating func start(at now: Date) {
        startedAt = now
        pausedAt = nil
        pausedTotal = 0
    }

    public mutating func pause(at now: Date) {
        guard startedAt != nil, pausedAt == nil else { return }
        pausedAt = now
    }

    public mutating func resume(at now: Date) {
        guard let p = pausedAt else { return }
        pausedTotal += now.timeIntervalSince(p)
        pausedAt = nil
    }

    public func elapsed(at now: Date) -> TimeInterval {
        guard let s = startedAt else { return 0 }
        let end = pausedAt ?? now
        return max(0, end.timeIntervalSince(s) - pausedTotal)
    }
}
```

- [ ] **Step 4: Viết TimelineMapper.swift**

`Sources/ScreenRecCore/Recording/TimelineMapper.swift`:

```swift
import Foundation

public enum MediaTrack: Hashable, Sendable {
    case video, system, mic
}

public enum MapDecision: Equatable, Sendable {
    case drop
    case write(fileTime: Double, silence: Bool)
}

/// Ánh xạ thời gian gốc (host time của ScreenCaptureKit) sang thời gian trong file.
/// Khung hình đầu tiên là 0. Đoạn tạm dừng bị cắt bỏ, cùng một độ lệch cho mọi track.
/// Không đụng tới framework nào nên test được trực tiếp.
public final class TimelineMapper {
    public let audioTracks: [MediaTrack]
    public private(set) var isMicMuted = false

    private var origin: Double?
    private var lastVideoTime: Double?
    private var closedPauses: [(start: Double, end: Double)] = []
    private var openPause: Double?
    private var pausedBeforeOrigin = false

    public init(hasMic: Bool) {
        audioTracks = hasMic ? [.system, .mic] : [.system]
    }

    public var isPaused: Bool { openPause != nil || pausedBeforeOrigin }

    public func pause(at host: Double) {
        guard !isPaused else { return }
        if origin == nil { pausedBeforeOrigin = true } else { openPause = host }
    }

    public func resume(at host: Double) {
        if pausedBeforeOrigin {
            pausedBeforeOrigin = false
            return
        }
        guard let start = openPause else { return }
        closedPauses.append((start, host))
        openPause = nil
    }

    public func setMicMuted(_ muted: Bool) { isMicMuted = muted }

    public func map(_ track: MediaTrack, hostTime: Double) -> MapDecision {
        if pausedBeforeOrigin || isInsidePause(hostTime) { return .drop }
        if track == .video {
            if origin == nil { origin = hostTime }
            guard let t = fileTime(hostTime), t >= 0 else { return .drop }
            if let last = lastVideoTime, t <= last { return .drop }
            lastVideoTime = t
            return .write(fileTime: t, silence: false)
        }
        guard audioTracks.contains(track), let t = fileTime(hostTime), t >= 0 else { return .drop }
        return .write(fileTime: t, silence: track == .mic && isMicMuted)
    }

    private func isInsidePause(_ host: Double) -> Bool {
        if let s = openPause, host >= s { return true }
        return closedPauses.contains { host >= $0.start && host < $0.end }
    }

    private func fileTime(_ host: Double) -> Double? {
        guard let o = origin else { return nil }
        let paused = closedPauses.filter { $0.end <= host }.reduce(0) { $0 + ($1.end - $1.start) }
        return host - o - paused
    }
}
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter "RecordingClockTests|TimelineMapperTests"`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/ScreenRecCore/Recording/RecordingClock.swift Sources/ScreenRecCore/Recording/TimelineMapper.swift Tests/ScreenRecCoreTests/TimelineTests.swift
git commit -m "feat: map capture time to file time with pause and mute" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---
### Task 9: Buffer PCM: PCMFormat, AudioBufferFactory, AudioBufferReader

**Files:**
- Create: `Sources/ScreenRecCore/Recording/PCMBuffers.swift`, `Tests/ScreenRecCoreTests/PCMBufferTests.swift`

**Interfaces:**
- Produces:
  - `struct PCMFormat: Equatable { sampleRate: Double; channels: Int; interleaved: Bool }` với `static let canonical` (48 kHz, 2 kênh, xen kẽ), `init?(_ desc: CMFormatDescription)` (chỉ nhận Float32 LPCM), `streamDescription: AudioStreamBasicDescription`.
  - `enum AudioBufferFactory` với `make(format:start:frames:sample:) throws -> CMSampleBuffer` (closure `(frame, channel) -> Float`), `make(format:start:interleaved: [Float]) throws -> CMSampleBuffer`, `silence(format:start:frames:) throws -> CMSampleBuffer`, `forEachSilenceChunk(format:frames: Range<Int64>, _ body: (CMSampleBuffer) throws -> Void) throws` (mỗi buffer tối đa 1 giây, PTS tính theo số mẫu trên timescale = sample rate).
  - `enum AudioBufferReader` với `planes(_ sb: CMSampleBuffer) throws -> (format: PCMFormat, planes: [[Float]])` (mỗi kênh một mảng).
  - `enum PCMError: Error { case unsupportedFormat, status(OSStatus) }`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/PCMBufferTests.swift`:

```swift
import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct PCMBufferTests {
    @Test func interleavedRoundTrip() throws {
        let fmt = PCMFormat.canonical
        let sb = try AudioBufferFactory.make(format: fmt, start: CMTime(value: 480, timescale: 48_000), frames: 4) { f, c in Float(f * 10 + c) }
        #expect(CMSampleBufferGetNumSamples(sb) == 4)
        #expect(CMSampleBufferGetPresentationTimeStamp(sb) == CMTime(value: 480, timescale: 48_000))
        let (read, planes) = try AudioBufferReader.planes(sb)
        #expect(read == fmt)
        #expect(planes == [[0, 10, 20, 30], [1, 11, 21, 31]])
    }

    @Test func nonInterleavedRoundTripLikeScreenCaptureKit() throws {
        let fmt = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false)
        let sb = try AudioBufferFactory.make(format: fmt, start: .zero, frames: 3) { f, c in c == 0 ? Float(f) : Float(-f) }
        let (read, planes) = try AudioBufferReader.planes(sb)
        #expect(read == fmt)
        #expect(planes == [[0, 1, 2], [0, -1, -2]])
    }

    @Test func makeFromInterleavedArray() throws {
        let sb = try AudioBufferFactory.make(format: .canonical, start: .zero, interleaved: [1, 2, 3, 4])
        let (_, planes) = try AudioBufferReader.planes(sb)
        #expect(planes == [[1, 3], [2, 4]])
    }

    @Test func formatFromDescription() throws {
        let sb = try AudioBufferFactory.silence(format: PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false), start: .zero, frames: 10)
        let desc = try #require(CMSampleBufferGetFormatDescription(sb))
        #expect(PCMFormat(desc) == PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false))
    }

    @Test func silenceChunksAreContiguousAndAtMostOneSecond() throws {
        var starts: [Int64] = []
        var sizes: [Int] = []
        try AudioBufferFactory.forEachSilenceChunk(format: .canonical, frames: 1_000..<121_000) { sb in
            starts.append(CMSampleBufferGetPresentationTimeStamp(sb).value)
            sizes.append(CMSampleBufferGetNumSamples(sb))
        }
        #expect(starts == [1_000, 49_000, 97_000])
        #expect(sizes == [48_000, 48_000, 24_000])
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter PCMBufferTests`
Expected: lỗi biên dịch, chưa có `PCMFormat`.

- [ ] **Step 3: Viết PCMBuffers.swift**

`Sources/ScreenRecCore/Recording/PCMBuffers.swift`:

```swift
import AudioToolbox
import CoreMedia
import Foundation

public enum PCMError: Error, Equatable {
    case unsupportedFormat
    case status(OSStatus)
}

/// Định dạng Float32 LPCM. ScreenCaptureKit gửi dạng không xen kẽ (mỗi kênh một vùng nhớ).
public struct PCMFormat: Equatable, Sendable {
    public var sampleRate: Double
    public var channels: Int
    public var interleaved: Bool

    public static let canonical = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: true)

    public init(sampleRate: Double, channels: Int, interleaved: Bool) {
        self.sampleRate = sampleRate
        self.channels = channels
        self.interleaved = interleaved
    }

    public init?(_ desc: CMFormatDescription) {
        guard let p = CMAudioFormatDescriptionGetStreamBasicDescription(desc) else { return nil }
        let a = p.pointee
        guard a.mFormatID == kAudioFormatLinearPCM,
              a.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              a.mBitsPerChannel == 32 else { return nil }
        self.init(sampleRate: a.mSampleRate,
                  channels: Int(a.mChannelsPerFrame),
                  interleaved: a.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0)
    }

    public var streamDescription: AudioStreamBasicDescription {
        let bytesPerFrame = UInt32(interleaved ? 4 * channels : 4)
        var flags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked
        if !interleaved { flags |= kAudioFormatFlagIsNonInterleaved }
        return AudioStreamBasicDescription(
            mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
            mBytesPerPacket: bytesPerFrame, mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame,
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
    }
}

public enum AudioBufferFactory {
    /// Tạo buffer tiếng. `sample(frame, channel)` trả giá trị từng mẫu.
    public static func make(format: PCMFormat, start: CMTime, frames: Int, sample: (Int, Int) -> Float) throws -> CMSampleBuffer {
        var values = [Float](repeating: 0, count: frames * format.channels)
        for f in 0..<frames {
            for c in 0..<format.channels {
                values[index(format, frames, f, c)] = sample(f, c)
            }
        }
        return try build(format: format, start: start, frames: frames, values: values)
    }

    /// Tạo buffer từ mảng mẫu xen kẽ (L R L R ...).
    public static func make(format: PCMFormat, start: CMTime, interleaved samples: [Float]) throws -> CMSampleBuffer {
        let frames = samples.count / format.channels
        if format.interleaved { return try build(format: format, start: start, frames: frames, values: samples) }
        return try make(format: format, start: start, frames: frames) { f, c in samples[f * format.channels + c] }
    }

    public static func silence(format: PCMFormat, start: CMTime, frames: Int) throws -> CMSampleBuffer {
        try build(format: format, start: start, frames: frames, values: [Float](repeating: 0, count: frames * format.channels))
    }

    /// Chia khoảng mẫu `frames` thành các buffer im lặng tối đa 1 giây để không giữ cả khoảng dài trong bộ nhớ.
    public static func forEachSilenceChunk(format: PCMFormat, frames: Range<Int64>, _ body: (CMSampleBuffer) throws -> Void) throws {
        let chunk = Int64(format.sampleRate)
        var frame = frames.lowerBound
        while frame < frames.upperBound {
            let n = min(chunk, frames.upperBound - frame)
            try body(silence(format: format, start: CMTime(value: frame, timescale: CMTimeScale(format.sampleRate)), frames: Int(n)))
            frame += n
        }
    }

    private static func index(_ format: PCMFormat, _ frames: Int, _ f: Int, _ c: Int) -> Int {
        format.interleaved ? f * format.channels + c : c * frames + f
    }

    private static func build(format: PCMFormat, start: CMTime, frames: Int, values: [Float]) throws -> CMSampleBuffer {
        var asbd = format.streamDescription
        var desc: CMAudioFormatDescription?
        var st = CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
                                                magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &desc)
        guard st == noErr, let desc else { throw PCMError.status(st) }
        let bytes = values.count * MemoryLayout<Float>.size
        var block: CMBlockBuffer?
        st = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
                                                blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                                                dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard st == kCMBlockBufferNoErr, let block else { throw PCMError.status(st) }
        st = values.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        }
        guard st == kCMBlockBufferNoErr else { throw PCMError.status(st) }
        var sb: CMSampleBuffer?
        st = CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: block,
                                                                  formatDescription: desc, sampleCount: frames,
                                                                  presentationTimeStamp: start, packetDescriptions: nil,
                                                                  sampleBufferOut: &sb)
        guard st == noErr, let sb else { throw PCMError.status(st) }
        return sb
    }
}

public enum AudioBufferReader {
    /// Đọc buffer Float32 thành từng kênh.
    public static func planes(_ sb: CMSampleBuffer) throws -> (format: PCMFormat, planes: [[Float]]) {
        guard let desc = CMSampleBufferGetFormatDescription(sb), let fmt = PCMFormat(desc) else { throw PCMError.unsupportedFormat }
        let frames = CMSampleBufferGetNumSamples(sb)
        var needed = 0
        var st = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sb, bufferListSizeNeededOut: &needed, bufferListOut: nil, bufferListSize: 0,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        guard st == noErr else { throw PCMError.status(st) }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: needed, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        let listPointer = raw.bindMemory(to: AudioBufferList.self, capacity: 1)
        var block: CMBlockBuffer?
        st = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sb, bufferListSizeNeededOut: nil, bufferListOut: listPointer, bufferListSize: needed,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, blockBufferOut: &block)
        guard st == noErr else { throw PCMError.status(st) }
        return withExtendedLifetime(block) {
            let list = UnsafeMutableAudioBufferListPointer(listPointer)
            var planes = [[Float]](repeating: [], count: fmt.channels)
            if fmt.interleaved {
                guard let data = list[0].mData else { return (fmt, planes) }
                let p = data.assumingMemoryBound(to: Float.self)
                for c in 0..<fmt.channels {
                    planes[c] = (0..<frames).map { p[$0 * fmt.channels + c] }
                }
            } else {
                for c in 0..<min(fmt.channels, list.count) {
                    guard let data = list[c].mData else { continue }
                    planes[c] = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: frames))
                }
            }
            return (fmt, planes)
        }
    }
}
```

- [ ] **Step 4: Chạy test, thấy qua**

Run: `scripts/test.sh --filter PCMBufferTests`
Expected: PASS. Nếu `nonInterleavedRoundTripLikeScreenCaptureKit` sai thứ tự giá trị, CoreMedia đang không tự chia vùng nhớ theo kênh: đổi `build` để tạo `AudioBufferList` có `channels` buffer rồi dùng `CMSampleBufferSetDataBufferFromAudioBufferList`.

- [ ] **Step 5: Commit**

```bash
git add Sources/ScreenRecCore/Recording/PCMBuffers.swift Tests/ScreenRecCoreTests/PCMBufferTests.swift
git commit -m "feat: create and read Float32 PCM sample buffers" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 10: AudioNormalizer và AudioCursor

**Files:**
- Create: `Sources/ScreenRecCore/Recording/AudioNormalizer.swift`, `Sources/ScreenRecCore/Recording/AudioCursor.swift`, `Tests/ScreenRecCoreTests/AudioNormalizeCursorTests.swift`

**Interfaces:**
- Consumes: `PCMFormat`, `AudioBufferFactory`, `AudioBufferReader` (Task 9).
- Produces:
  - `final class AudioNormalizer` với `static let sampleRate: Double = 48_000`, `normalize(_ sb: CMSampleBuffer) throws -> [Float]` (Float32 stereo xen kẽ 48 kHz; mono nhân đôi kênh; sample rate khác thì đổi bằng `AVAudioConverter`, giữ trạng thái giữa các buffer).
  - `struct AudioCursor` với `init(sampleRate: Double, tolerance: Double = 0.1)`, `nextFrame: Int64`, `enum Placement: Equatable { case drop; case place(start: Int64, silence: Range<Int64>?) }`, `mutating place(fileTime: Double, frames: Int) -> Placement`, `mutating fill(to time: Double, ifBehindBy behind: Double = 0) -> Range<Int64>?`.
- Quy tắc của AudioCursor: buffer đặt nối liền buffer trước. Thời điểm thật lệch quá 100 ms về sau thì chèn im lặng (máy im, mic rút). Lệch quá 100 ms về trước (đồng hồ tiếng chạy nhanh) thì bỏ buffer để kéo về.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/AudioNormalizeCursorTests.swift`:

```swift
import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct AudioNormalizerTests {
    @Test func monoIsDuplicatedToStereo() throws {
        let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 48_000, channels: 1, interleaved: false), start: .zero, frames: 3) { f, _ in Float(f) }
        #expect(try AudioNormalizer().normalize(sb) == [0, 0, 1, 1, 2, 2])
    }

    @Test func nonInterleavedStereoIsInterleaved() throws {
        let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false), start: .zero, frames: 2) { f, c in Float(f * 10 + c) }
        #expect(try AudioNormalizer().normalize(sb) == [0, 1, 10, 11])
    }

    @Test func otherSampleRatesAreResampled() throws {
        let normalizer = AudioNormalizer()
        var total = 0
        for i in 0..<10 {
            let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false),
                                                 start: CMTime(value: CMTimeValue(i * 2_400), timescale: 24_000), frames: 2_400) { f, _ in
                Float(0.5 * sin(2 * Double.pi * 440 * Double(i * 2_400 + f) / 24_000))
            }
            total += try normalizer.normalize(sb).count / 2
        }
        // 1 giây ở 24 kHz thành khoảng 48.000 mẫu ở 48 kHz (bộ đổi giữ lại vài mẫu đầu).
        #expect(total > 47_000 && total <= 48_100)
    }
}

@Suite struct AudioCursorTests {
    @Test func contiguousWithinTolerance() {
        var c = AudioCursor(sampleRate: 48_000)
        #expect(c.place(fileTime: 0, frames: 480) == .place(start: 0, silence: nil))
        #expect(c.place(fileTime: 0.0105, frames: 480) == .place(start: 480, silence: nil))
        #expect(c.nextFrame == 960)
    }

    @Test func gapOverHundredMillisecondsIsFilledWithSilence() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 480)
        #expect(c.place(fileTime: 0.5, frames: 480) == .place(start: 24_000, silence: 480..<24_000))
        #expect(c.nextFrame == 24_480)
    }

    @Test func runningAheadDropsBuffer() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 24_480)
        #expect(c.place(fileTime: 0.2, frames: 480) == .drop)
        #expect(c.nextFrame == 24_480)
    }

    @Test func fillBehindVideoOnlyWhenFarBehind() {
        var c = AudioCursor(sampleRate: 48_000)
        #expect(c.fill(to: 0.4, ifBehindBy: 0.5) == nil)
        #expect(c.fill(to: 1.6, ifBehindBy: 0.5) == 0..<76_800)
        #expect(c.fill(to: 2.0) == 76_800..<96_000)
        #expect(c.fill(to: 2.0) == nil)
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter "AudioNormalizerTests|AudioCursorTests"`
Expected: lỗi biên dịch, chưa có `AudioNormalizer`, `AudioCursor`.

- [ ] **Step 3: Viết AudioNormalizer.swift**

`Sources/ScreenRecCore/Recording/AudioNormalizer.swift`:

```swift
import AVFoundation
import CoreMedia

public enum NormalizeError: Error { case convertFailed }

/// Chuẩn hóa mọi buffer tiếng về Float32 stereo xen kẽ 48 kHz, để mỗi track của file trung gian chỉ có một định dạng
/// và đoạn im lặng chèn vào luôn khớp định dạng.
public final class AudioNormalizer {
    public static let sampleRate: Double = 48_000

    private var converter: AVAudioConverter?
    private var converterRate: Double = 0

    public init() {}

    public func normalize(_ sb: CMSampleBuffer) throws -> [Float] {
        let (format, planes) = try AudioBufferReader.planes(sb)
        let stereo = Self.toStereo(planes)
        if format.sampleRate == Self.sampleRate { return Self.interleave(stereo) }
        return try resample(stereo, from: format.sampleRate)
    }

    static func toStereo(_ planes: [[Float]]) -> [[Float]] {
        switch planes.count {
        case 0: return [[], []]
        case 1: return [planes[0], planes[0]]
        default: return [planes[0], planes[1]]
        }
    }

    static func interleave(_ s: [[Float]]) -> [Float] {
        let n = s[0].count
        var out = [Float](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = s[0][i]
            out[2 * i + 1] = s[1][i]
        }
        return out
    }

    private func resample(_ stereo: [[Float]], from rate: Double) throws -> [Float] {
        guard let inFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false),
              let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 2, interleaved: false)
        else { throw NormalizeError.convertFailed }
        if converter == nil || converterRate != rate {
            converter = AVAudioConverter(from: inFmt, to: outFmt)
            converterRate = rate
        }
        guard let converter else { throw NormalizeError.convertFailed }
        let frames = stereo[0].count
        guard frames > 0, let input = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: AVAudioFrameCount(frames)) else { return [] }
        input.frameLength = AVAudioFrameCount(frames)
        for c in 0..<2 {
            stereo[c].withUnsafeBufferPointer { input.floatChannelData![c].update(from: $0.baseAddress!, count: frames) }
        }
        let capacity = AVAudioFrameCount(Double(frames) * Self.sampleRate / rate) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: capacity) else { throw NormalizeError.convertFailed }
        var fed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if fed {
                outStatus.pointee = .noDataNow
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return input
        }
        guard status != .error else { throw error ?? NormalizeError.convertFailed }
        let n = Int(output.frameLength)
        let l = output.floatChannelData![0]
        let r = output.floatChannelData![1]
        var out = [Float](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = l[i]
            out[2 * i + 1] = r[i]
        }
        return out
    }
}
```

- [ ] **Step 4: Viết AudioCursor.swift**

`Sources/ScreenRecCore/Recording/AudioCursor.swift`:

```swift
import Foundation

/// Vị trí ghi tiếp theo (tính bằng mẫu) của một track tiếng trong file trung gian.
/// Giữ track liền mạch, chèn im lặng khi thiếu dữ liệu, để bản trộn và mp3 luôn dài bằng video.
public struct AudioCursor: Equatable, Sendable {
    public enum Placement: Equatable, Sendable {
        case drop
        case place(start: Int64, silence: Range<Int64>?)
    }

    public let sampleRate: Double
    public let tolerance: Double
    public private(set) var nextFrame: Int64 = 0

    public init(sampleRate: Double, tolerance: Double = 0.1) {
        self.sampleRate = sampleRate
        self.tolerance = tolerance
    }

    public mutating func place(fileTime: Double, frames: Int) -> Placement {
        let target = Int64((fileTime * sampleRate).rounded())
        let tol = Int64(tolerance * sampleRate)
        var silence: Range<Int64>?
        if target - nextFrame > tol {
            silence = nextFrame..<target
            nextFrame = target
        } else if nextFrame - target > tol {
            return .drop
        }
        let start = nextFrame
        nextFrame += Int64(frames)
        return .place(start: start, silence: silence)
    }

    /// Lấp im lặng tới `time` nếu track đang tụt sau `time` quá `behind` giây. `behind` bằng 0 là lấp mọi khoảng hở.
    public mutating func fill(to time: Double, ifBehindBy behind: Double = 0) -> Range<Int64>? {
        let target = Int64((time * sampleRate).rounded())
        guard target > nextFrame, Double(target - nextFrame) / sampleRate > behind else { return nil }
        defer { nextFrame = target }
        return nextFrame..<target
    }
}
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter "AudioNormalizerTests|AudioCursorTests"`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/ScreenRecCore/Recording/AudioNormalizer.swift Sources/ScreenRecCore/Recording/AudioCursor.swift Tests/ScreenRecCoreTests/AudioNormalizeCursorTests.swift
git commit -m "feat: normalize audio and keep tracks contiguous" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 11: IntermediateWriter

**Files:**
- Create: `Sources/ScreenRecCore/Recording/IntermediateWriter.swift`, `Tests/ScreenRecCoreTests/Support/Synthetic.swift`, `Tests/ScreenRecCoreTests/IntermediateWriterTests.swift`

**Interfaces:**
- Consumes: `MediaTrack` (Task 8), `PCMFormat`, `AudioBufferFactory` (Task 9), `AudioNormalizer`, `AudioCursor` (Task 10).
- Produces:
  - `struct WriterConfig` với `init(url:width:height:fps:videoBitrate:hasMic:fragmentSeconds: Double = 10, realTime: Bool = true)`.
  - `final class IntermediateWriter` với `init(config:) throws`, `start() throws`, `appendVideo(_:at:wait:) -> Bool`, `appendAudio(_:track:at:silence:wait:) -> Bool`, `fillAudio(to:ifBehindBy:wait:)`, `finish() async throws`, `droppedBuffers: Int`, `lastVideoTime: Double?`, `static func aacSettings(channels:bitrate:) -> [String: Any]`.
  - `enum WriterError: Error { case cannotCreate(Error), cannotAddInput, cannotStart(Error?), finishFailed(Error?) }`.
  - Test support: `Synthetic.videoFrame(width:height:pts:shade:)`, `Synthetic.sine(_:startFrame:frames:pts:format:)`, `Synthetic.writeIntermediate(to:seconds:hasMic:micMuted:systemUntil:snapshot:) async throws`.
- `wait: true` chỉ dùng trong test và lúc kết thúc: chờ input sẵn sàng thay vì bỏ buffer.

- [ ] **Step 1: Viết hàm hỗ trợ test**

`Tests/ScreenRecCoreTests/Support/Synthetic.swift`:

```swift
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
@testable import ScreenRecCore

enum Synthetic {
    static func videoFrame(width: Int = 320, height: Int = 240, pts: CMTime, shade: UInt8 = 128) -> CMSampleBuffer {
        var pb: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs, &pb)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer), Int32(shade), CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        var fmt: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &fmt)
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescription: fmt!,
                                                 sampleTiming: &timing, sampleBufferOut: &sb)
        return sb!
    }

    /// Sóng sin, mặc định không xen kẽ như buffer của ScreenCaptureKit.
    static func sine(_ freq: Double, startFrame: Int, frames: Int, pts: CMTime? = nil,
                     format: PCMFormat = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false)) -> CMSampleBuffer {
        let start = pts ?? CMTime(value: CMTimeValue(startFrame), timescale: CMTimeScale(format.sampleRate))
        return try! AudioBufferFactory.make(format: format, start: start, frames: frames) { f, _ in
            Float(0.3 * sin(2 * Double.pi * freq * Double(startFrame + f) / format.sampleRate))
        }
    }

    /// File trung gian mẫu: video 320x240 30 fps, track hệ thống sin 440 Hz, track mic sin 880 Hz.
    /// `micMuted`: khoảng giây mic bị tắt tiếng. `systemUntil`: tiếng hệ thống ngừng gửi từ giây này.
    /// `snapshot`: chép file ra chỗ khác giữa chừng, giả lập app bị tắt đột ngột.
    static func writeIntermediate(to url: URL, seconds: Double, hasMic: Bool = true, micMuted: Range<Double>? = nil,
                                  systemUntil: Double? = nil, snapshot: (at: Double, url: URL)? = nil) async throws {
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: hasMic, fragmentSeconds: 1, realTime: false))
        try writer.start()
        let chunk = 1_600 // 48000 / 30
        for i in 0..<Int(seconds * 30) {
            let t = Double(i) / 30
            writer.appendVideo(videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i % 255)), at: t, wait: true)
            if systemUntil.map({ t < $0 }) ?? true {
                writer.appendAudio(sine(440, startFrame: i * chunk, frames: chunk), track: .system, at: t, wait: true)
            }
            if hasMic {
                writer.appendAudio(sine(880, startFrame: i * chunk, frames: chunk), track: .mic, at: t,
                                   silence: micMuted?.contains(t) ?? false, wait: true)
            }
            if let s = snapshot, i == Int(s.at * 30) {
                try await Task.sleep(for: .milliseconds(800))
                try FileManager.default.copyItem(at: url, to: s.url)
            }
        }
        try await writer.finish()
    }

    static func tempURL(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("screenrec-\(UUID().uuidString).\(ext)")
    }
}
```

- [ ] **Step 2: Viết test thất bại**

`Tests/ScreenRecCoreTests/IntermediateWriterTests.swift`:

```swift
import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct IntermediateWriterTests {
    @Test func writesVideoAndTwoAudioTracks() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 3)
        let asset = AVURLAsset(url: url)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 2)
        let duration = try await asset.load(.duration).seconds
        #expect(abs(duration - 3.0) < 0.1)
    }

    @Test func withoutMicHasOneAudioTrack() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 1, hasMic: false)
        #expect(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).count == 1)
    }

    @Test func silentSystemAudioStillCoversWholeVideo() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 3, hasMic: false, systemUntil: 0.5)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first)
        let range = try await track.load(.timeRange)
        #expect(range.duration.seconds > 2.9)
    }

    @Test func zeroDroppedBuffersWhenWaiting() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: false, realTime: false))
        try writer.start()
        for i in 0..<30 {
            writer.appendVideo(Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30)), at: Double(i) / 30, wait: true)
        }
        try await writer.finish()
        #expect(writer.droppedBuffers == 0)
        #expect(writer.lastVideoTime.map { abs($0 - 29.0 / 30) < 0.001 } == true)
    }
}
```

- [ ] **Step 3: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter IntermediateWriterTests`
Expected: lỗi biên dịch `cannot find 'IntermediateWriter' in scope`.

- [ ] **Step 4: Viết IntermediateWriter.swift**

`Sources/ScreenRecCore/Recording/IntermediateWriter.swift`:

```swift
import AVFoundation
import CoreMedia

public struct WriterConfig: Sendable {
    public var url: URL
    public var width: Int
    public var height: Int
    public var fps: Int
    public var videoBitrate: Int
    public var hasMic: Bool
    public var fragmentSeconds: Double
    public var realTime: Bool

    public init(url: URL, width: Int, height: Int, fps: Int, videoBitrate: Int, hasMic: Bool,
                fragmentSeconds: Double = 10, realTime: Bool = true) {
        self.url = url
        self.width = width
        self.height = height
        self.fps = fps
        self.videoBitrate = videoBitrate
        self.hasMic = hasMic
        self.fragmentSeconds = fragmentSeconds
        self.realTime = realTime
    }
}

public enum WriterError: Error {
    case cannotCreate(Error)
    case cannotAddInput
    case cannotStart(Error?)
    case finishFailed(Error?)
}

/// Ghi file .mov phân mảnh trong lúc ghi (D7, NFR-05): video H.264, track 0 tiếng hệ thống, track 1 tiếng mic.
/// Không thread-safe: mọi lời gọi phải từ cùng một hàng đợi nối tiếp.
public final class IntermediateWriter {
    public let config: WriterConfig
    public private(set) var droppedBuffers = 0
    public private(set) var lastVideoTime: Double?

    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audioTracks: [MediaTrack]
    private var audioInputs: [MediaTrack: AVAssetWriterInput] = [:]
    private var normalizers: [MediaTrack: AudioNormalizer] = [:]
    private var cursors: [MediaTrack: AudioCursor] = [:]
    private var sessionEnd = CMTime.zero

    public static func aacSettings(channels: Int = 2, bitrate: Int = 192_000) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: bitrate]
    }

    public init(config: WriterConfig) throws {
        self.config = config
        do {
            writer = try AVAssetWriter(outputURL: config.url, fileType: .mov)
        } catch {
            throw WriterError.cannotCreate(error)
        }
        writer.movieFragmentInterval = CMTime(seconds: config.fragmentSeconds, preferredTimescale: 600)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: config.width,
            AVVideoHeightKey: config.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: config.videoBitrate,
                AVVideoExpectedSourceFrameRateKey: config.fps,
                AVVideoMaxKeyFrameIntervalKey: config.fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ] as [String: Any],
        ])
        video.expectsMediaDataInRealTime = config.realTime
        guard writer.canAdd(video) else { throw WriterError.cannotAddInput }
        writer.add(video)
        audioTracks = config.hasMic ? [.system, .mic] : [.system]
        for track in audioTracks {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: Self.aacSettings())
            input.expectsMediaDataInRealTime = config.realTime
            guard writer.canAdd(input) else { throw WriterError.cannotAddInput }
            writer.add(input)
            audioInputs[track] = input
            normalizers[track] = AudioNormalizer()
            cursors[track] = AudioCursor(sampleRate: AudioNormalizer.sampleRate)
        }
    }

    public func start() throws {
        guard writer.startWriting() else { throw WriterError.cannotStart(writer.error) }
        writer.startSession(atSourceTime: .zero)
    }

    @discardableResult
    public func appendVideo(_ sb: CMSampleBuffer, at fileTime: Double, wait: Bool = false) -> Bool {
        let pts = CMTime(seconds: fileTime, preferredTimescale: 600)
        guard let copy = SampleRetimer.retime(sb, to: pts) else {
            droppedBuffers += 1
            return false
        }
        let ok = append(copy, to: video, wait: wait)
        if ok {
            lastVideoTime = fileTime
            extendEnd(pts + CMTime(value: 1, timescale: CMTimeScale(config.fps)))
        }
        return ok
    }

    @discardableResult
    public func appendAudio(_ sb: CMSampleBuffer, track: MediaTrack, at fileTime: Double, silence: Bool = false, wait: Bool = false) -> Bool {
        guard let input = audioInputs[track], let normalizer = normalizers[track], var cursor = cursors[track] else { return false }
        guard var samples = try? normalizer.normalize(sb), !samples.isEmpty else {
            droppedBuffers += 1
            return false
        }
        if silence { samples = [Float](repeating: 0, count: samples.count) }
        let placement = cursor.place(fileTime: fileTime, frames: samples.count / 2)
        cursors[track] = cursor
        guard case let .place(start, gap) = placement else {
            droppedBuffers += 1
            return false
        }
        if let gap { appendSilence(gap, to: input, wait: wait) }
        guard let buffer = try? AudioBufferFactory.make(format: .canonical, start: CMTime(value: start, timescale: 48_000), interleaved: samples)
        else { return false }
        return append(buffer, to: input, wait: wait)
    }

    /// Lấp im lặng cho mọi track tiếng tới `time` nếu track tụt sau quá `behind` giây.
    /// Gọi sau mỗi khung hình (behind 0,5, time = video - 0,5) để AVAssetWriter không nghẽn khi một track ngừng gửi dữ liệu.
    public func fillAudio(to time: Double, ifBehindBy behind: Double, wait: Bool = false) {
        for track in audioTracks {
            guard let input = audioInputs[track], var cursor = cursors[track] else { continue }
            if let gap = cursor.fill(to: time, ifBehindBy: behind) { appendSilence(gap, to: input, wait: wait) }
            cursors[track] = cursor
        }
    }

    public func finish() async throws {
        guard writer.status == .writing else { throw WriterError.finishFailed(writer.error) }
        // BR-11: track tiếng luôn dài bằng video, kể cả khi máy im lặng suốt buổi.
        if let v = lastVideoTime { fillAudio(to: v + 1 / Double(config.fps), ifBehindBy: 0, wait: true) }
        video.markAsFinished()
        audioInputs.values.forEach { $0.markAsFinished() }
        writer.endSession(atSourceTime: sessionEnd)
        await writer.finishWriting()
        guard writer.status == .completed else { throw WriterError.finishFailed(writer.error) }
    }

    private func appendSilence(_ frames: Range<Int64>, to input: AVAssetWriterInput, wait: Bool) {
        try? AudioBufferFactory.forEachSilenceChunk(format: .canonical, frames: frames) { chunk in
            _ = append(chunk, to: input, wait: wait)
        }
    }

    private func append(_ sb: CMSampleBuffer, to input: AVAssetWriterInput, wait: Bool) -> Bool {
        if wait {
            let deadline = Date().addingTimeInterval(5)
            while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
        guard writer.status == .writing, input.isReadyForMoreMediaData, input.append(sb) else {
            droppedBuffers += 1
            return false
        }
        let end = CMSampleBufferGetPresentationTimeStamp(sb) + CMSampleBufferGetDuration(sb)
        if end.isNumeric { extendEnd(end) }
        return true
    }

    private func extendEnd(_ t: CMTime) {
        if t > sessionEnd { sessionEnd = t }
    }
}

enum SampleRetimer {
    /// Bản sao của buffer với PTS mới, giữ nguyên dữ liệu và attachment.
    static func retime(_ sb: CMSampleBuffer, to pts: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count) == noErr, count > 0
        else { return nil }
        var infos = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: count, arrayToFill: &infos, entriesNeededOut: &count) == noErr
        else { return nil }
        let delta = CMTimeSubtract(pts, infos[0].presentationTimeStamp)
        for i in infos.indices {
            infos[i].presentationTimeStamp = CMTimeAdd(infos[i].presentationTimeStamp, delta)
            if infos[i].decodeTimeStamp.isValid { infos[i].decodeTimeStamp = CMTimeAdd(infos[i].decodeTimeStamp, delta) }
        }
        var out: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault, sampleBuffer: sb, sampleTimingEntryCount: count,
                                                    sampleTimingArray: &infos, sampleBufferOut: &out) == noErr
        else { return nil }
        return out
    }
}
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter IntermediateWriterTests`
Expected: PASS cả 4 test.

- [ ] **Step 6: Commit**

```bash
git add Sources/ScreenRecCore/Recording/IntermediateWriter.swift Tests/ScreenRecCoreTests/Support/Synthetic.swift Tests/ScreenRecCoreTests/IntermediateWriterTests.swift
git commit -m "feat: write fragmented intermediate movie with gap-free audio" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 12: SessionInfo, RecoveryStore, MediaProbe

**Files:**
- Create: `Sources/ScreenRecCore/Recording/RecoveryStore.swift`, `Tests/ScreenRecCoreTests/RecoveryStoreTests.swift`

**Interfaces:**
- Consumes: `Quality` (Task 4).
- Produces:
  - `struct SessionInfo: Codable, Equatable` với `startedAt: Date`, `sourceName: String`, `quality: Quality`, `hasMic: Bool`, `exportMp3: Bool`, `baseName: String`, `id: String` (yyyyMMdd-HHmmss theo giờ máy).
  - `struct PendingRecording: Equatable` với `directory: URL`, `info: SessionInfo`, `movieURL: URL` (`capture.mov`).
  - `struct RecoveryStore` với `init(saveFolder:)`, `root: URL`, `create(_ info:) throws -> PendingRecording`, `scanUnfinished() -> [PendingRecording]`, `remove(_:) throws`.
  - `enum MediaProbe { static func duration(of: URL) async -> Double? }`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/RecoveryStoreTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct RecoveryStoreTests {
    let folder: URL
    let store: RecoveryStore
    let info = SessionInfo(startedAt: Date(timeIntervalSince1970: 1_797_412_320), sourceName: "Màn hình tích hợp",
                           quality: .standard, hasMic: true, exportMp3: true, baseName: "ScreenRec 2026-12-16 09-12-00")

    init() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID().uuidString)", isDirectory: true)
        store = RecoveryStore(saveFolder: folder)
    }

    @Test func createWritesSessionJSONInHiddenFolder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let p = try store.create(info)
        #expect(p.directory.deletingLastPathComponent().lastPathComponent == ".screenrec-tmp")
        #expect(p.movieURL.lastPathComponent == "capture.mov")
        let data = try Data(contentsOf: p.directory.appendingPathComponent("session.json"))
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        #expect(try dec.decode(SessionInfo.self, from: data) == info)
    }

    @Test func scanFindsOnlySessionsWithMovieAndCleansEmptyOnes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let withMovie = try store.create(info)
        try Data([0, 1, 2]).write(to: withMovie.movieURL)
        var later = info
        later.startedAt = info.startedAt.addingTimeInterval(60)
        let empty = try store.create(later)

        let found = store.scanUnfinished()
        #expect(found == [withMovie])
        #expect(!FileManager.default.fileExists(atPath: empty.directory.path))
    }

    @Test func removeDeletesRootWhenEmpty() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let p = try store.create(info)
        try store.remove(p)
        #expect(!FileManager.default.fileExists(atPath: store.root.path))
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func probeReturnsNilForGarbage() async throws {
        let url = Synthetic.tempURL("mov")
        try Data([0, 1, 2]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await MediaProbe.duration(of: url) == nil)
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter RecoveryStoreTests`
Expected: lỗi biên dịch `cannot find 'RecoveryStore' in scope`.

- [ ] **Step 3: Viết RecoveryStore.swift**

`Sources/ScreenRecCore/Recording/RecoveryStore.swift`:

```swift
import AVFoundation
import Foundation

public struct SessionInfo: Codable, Equatable, Sendable {
    public var startedAt: Date
    public var sourceName: String
    public var quality: Quality
    public var hasMic: Bool
    public var exportMp3: Bool
    public var baseName: String

    public init(startedAt: Date, sourceName: String, quality: Quality, hasMic: Bool, exportMp3: Bool, baseName: String) {
        self.startedAt = startedAt
        self.sourceName = sourceName
        self.quality = quality
        self.hasMic = hasMic
        self.exportMp3 = exportMp3
        self.baseName = baseName
    }

    public var id: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: startedAt)
    }
}

public struct PendingRecording: Equatable, Sendable {
    public let directory: URL
    public let info: SessionInfo
    public var movieURL: URL { directory.appendingPathComponent("capture.mov") }
}

/// Thư mục tạm `.screenrec-tmp/<id>/` trong thư mục lưu (BR-14).
public struct RecoveryStore {
    public static let folderName = ".screenrec-tmp"
    public let saveFolder: URL

    public init(saveFolder: URL) { self.saveFolder = saveFolder }

    public var root: URL { saveFolder.appendingPathComponent(Self.folderName, isDirectory: true) }

    public func create(_ info: SessionInfo) throws -> PendingRecording {
        let fm = FileManager.default
        var dir = root.appendingPathComponent(info.id, isDirectory: true)
        var n = 2
        while fm.fileExists(atPath: dir.path) {
            dir = root.appendingPathComponent("\(info.id)-\(n)", isDirectory: true)
            n += 1
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(info).write(to: dir.appendingPathComponent("session.json"), options: .atomic)
        return PendingRecording(directory: dir, info: info)
    }

    /// Bản ghi dở có cả session.json và capture.mov, cũ nhất trước. Thư mục không có capture.mov thì xóa luôn
    /// (app sập trước khi kịp ghi khung hình nào nên không còn gì để khôi phục).
    public func scanUnfinished() -> [PendingRecording] {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        var found: [PendingRecording] = []
        for dir in dirs {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("session.json")),
                  let info = try? dec.decode(SessionInfo.self, from: data) else { continue }
            let p = PendingRecording(directory: dir, info: info)
            if fm.fileExists(atPath: p.movieURL.path) { found.append(p) } else { try? fm.removeItem(at: dir) }
        }
        return found.sorted { $0.info.startedAt < $1.info.startedAt }
    }

    public func remove(_ p: PendingRecording) throws {
        let fm = FileManager.default
        try fm.removeItem(at: p.directory)
        if let rest = try? fm.contentsOfDirectory(atPath: root.path), rest.filter({ $0 != ".DS_Store" }).isEmpty {
            try? fm.removeItem(at: root)
        }
    }
}

public enum MediaProbe {
    public static func duration(of url: URL) async -> Double? {
        guard let d = try? await AVURLAsset(url: url).load(.duration), d.isNumeric, d.seconds > 0 else { return nil }
        return d.seconds
    }
}
```

- [ ] **Step 4: Chạy test, thấy qua**

Run: `scripts/test.sh --filter RecoveryStoreTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/ScreenRecCore/Recording/RecoveryStore.swift Tests/ScreenRecCoreTests/RecoveryStoreTests.swift
git commit -m "feat: keep unfinished recordings for crash recovery" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 13: PCMReader và Mp4Composer

**Files:**
- Create: `Sources/ScreenRecCore/Finalize/PCMReader.swift`, `Sources/ScreenRecCore/Finalize/Mp4Composer.swift`, `Tests/ScreenRecCoreTests/Mp4ComposerTests.swift`
- Modify: `Tests/ScreenRecCoreTests/Support/Synthetic.swift` (thêm hàm phân tích tiếng)

**Interfaces:**
- Consumes: `IntermediateWriter.aacSettings` (Task 11), `AudioBufferFactory`, `PCMFormat.canonical` (Task 9).
- Produces:
  - `enum PCMReader` với `static let settings: [String: Any]` (LPCM Float32 48 kHz stereo xen kẽ), `read(url:trackIndices:lenient:progress:body:) async throws` trong đó `trackIndices: [Int]?` (nil = mọi track tiếng), `body: (UnsafeBufferPointer<Float>) throws -> Void`.
  - `enum Mp4Composer` với `compose(input:output:lenient:progress:) async throws`.
  - `enum MediaError: Error { case noVideo, noAudio, read(Error?), write(Error?) }`.
  - `lenient: true` dùng khi khôi phục: đọc lỗi giữa chừng (file bị cắt ngang) thì giữ phần đã đọc.

- [ ] **Step 1: Thêm hàm phân tích tiếng vào Synthetic.swift**

Thêm vào cuối `enum Synthetic` trong `Tests/ScreenRecCoreTests/Support/Synthetic.swift`:

```swift
    /// Kênh trái của bản trộn các track `tracks` (nil = mọi track), 48 kHz.
    static func readLeft(_ url: URL, tracks: [Int]? = nil) async throws -> [Float] {
        var left: [Float] = []
        try await PCMReader.read(url: url, trackIndices: tracks) { chunk in
            var i = 0
            while i < chunk.count {
                left.append(chunk[i])
                i += 2
            }
        }
        return left
    }

    /// Năng lượng tại một tần số (thuật toán Goertzel).
    static func power(_ x: ArraySlice<Float>, freq: Double, sampleRate: Double = 48_000) -> Double {
        let k = 2 * cos(2 * Double.pi * freq / sampleRate)
        var s1 = 0.0
        var s2 = 0.0
        for v in x {
            let s0 = Double(v) + k * s1 - s2
            s2 = s1
            s1 = s0
        }
        return s1 * s1 + s2 * s2 - k * s1 * s2
    }

    static func rms(_ x: ArraySlice<Float>) -> Double {
        guard !x.isEmpty else { return 0 }
        return sqrt(x.reduce(0) { $0 + Double($1) * Double($1) } / Double(x.count))
    }
```

- [ ] **Step 2: Viết test thất bại**

`Tests/ScreenRecCoreTests/Mp4ComposerTests.swift`:

```swift
import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct Mp4ComposerTests {
    @Test func mp4HasOneAacTrackMixingSystemAndMic() async throws {
        let mov = Synthetic.tempURL("mov")
        let mp4 = Synthetic.tempURL("mp4")
        defer { [mov, mp4].forEach { try? FileManager.default.removeItem(at: $0) } }
        try await Synthetic.writeIntermediate(to: mov, seconds: 3)

        var last = 0.0
        try await Mp4Composer.compose(input: mov, output: mp4) { last = $0 }
        #expect(last == 1)

        let asset = AVURLAsset(url: mp4)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        let desc = try #require(try await audio[0].load(.formatDescriptions).first)
        #expect(CMFormatDescriptionGetMediaSubType(desc) == kAudioFormatMPEG4AAC)

        let left = try await Synthetic.readLeft(mp4)
        let middle = left[48_000..<96_000]
        let noise = Synthetic.power(middle, freq: 660)
        #expect(Synthetic.power(middle, freq: 440) > 100 * noise)
        #expect(Synthetic.power(middle, freq: 880) > 100 * noise)
    }

    @Test func readerSeparatesTracks() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 2)
        let system = try await Synthetic.readLeft(mov, tracks: [0])[24_000..<72_000]
        #expect(Synthetic.power(system, freq: 440) > 100 * Synthetic.power(system, freq: 880))
        let mic = try await Synthetic.readLeft(mov, tracks: [1])[24_000..<72_000]
        #expect(Synthetic.power(mic, freq: 880) > 100 * Synthetic.power(mic, freq: 440))
    }

    @Test func mutedMicIsSilentInMicTrack() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 3, micMuted: 1.0..<2.0)
        let mic = try await Synthetic.readLeft(mov, tracks: [1])
        #expect(Synthetic.rms(mic[9_600..<38_400]) > 0.1)    // 0,2 đến 0,8 giây
        #expect(Synthetic.rms(mic[57_600..<86_400]) < 0.01)  // 1,2 đến 1,8 giây
    }
}
```

- [ ] **Step 3: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter Mp4ComposerTests`
Expected: lỗi biên dịch, chưa có `PCMReader`, `Mp4Composer`.

- [ ] **Step 4: Viết PCMReader.swift**

`Sources/ScreenRecCore/Finalize/PCMReader.swift`:

```swift
import AVFoundation
import CoreMedia

public enum MediaError: Error {
    case noVideo
    case noAudio
    case read(Error?)
    case write(Error?)
}

public enum PCMReader {
    public static let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsNonInterleaved: false,
        AVLinearPCMIsBigEndianKey: false,
    ]

    /// Đọc bản trộn các track tiếng `trackIndices` (theo thứ tự track trong file; nil là mọi track),
    /// gọi `body` với từng khối Float32 stereo xen kẽ 48 kHz.
    public static func read(url: URL, trackIndices: [Int]?, lenient: Bool = false,
                            progress: (Double) -> Void = { _ in },
                            body: (UnsafeBufferPointer<Float>) throws -> Void) async throws {
        let asset = AVURLAsset(url: url)
        let all = try await asset.loadTracks(withMediaType: .audio)
        let tracks = trackIndices.map { $0.compactMap { all.indices.contains($0) ? all[$0] : nil } } ?? all
        guard !tracks.isEmpty else { throw MediaError.noAudio }
        let duration = try await asset.load(.duration).seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MediaError.read(nil) }
        reader.add(output)
        guard reader.startReading() else { throw MediaError.read(reader.error) }
        var scratch: [Float] = []
        var readAny = false
        while let sb = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sb) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            let count = bytes / MemoryLayout<Float>.size
            if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
            let st = scratch.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: raw.baseAddress!)
            }
            guard st == kCMBlockBufferNoErr else { throw MediaError.read(nil) }
            try scratch.withUnsafeBufferPointer { try body(UnsafeBufferPointer(rebasing: $0[0..<count])) }
            readAny = true
            if duration > 0 { progress(min(1, CMSampleBufferGetPresentationTimeStamp(sb).seconds / duration)) }
        }
        if reader.status == .failed && !(lenient && readAny) { throw MediaError.read(reader.error) }
        progress(1)
    }
}
```

- [ ] **Step 5: Viết Mp4Composer.swift**

`Sources/ScreenRecCore/Finalize/Mp4Composer.swift`:

```swift
import AVFoundation
import CoreMedia

/// Tạo mp4: hình lấy nguyên từ file trung gian (không mã hóa lại), tiếng là bản trộn mọi track, mã hóa AAC (D3, BR-11).
public enum Mp4Composer {
    public static func compose(input: URL, output: URL, lenient: Bool = false, progress: @escaping (Double) -> Void) async throws {
        let asset = AVURLAsset(url: input)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw MediaError.noVideo }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let duration = try await asset.load(.duration).seconds
        let videoFormat = try await videoTrack.load(.formatDescriptions).first

        try? FileManager.default.removeItem(at: output)
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true

        let videoOut = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        videoOut.alwaysCopiesSampleData = false
        reader.add(videoOut)
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoFormat)
        videoIn.expectsMediaDataInRealTime = false
        writer.add(videoIn)

        let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: IntermediateWriter.aacSettings())
        audioIn.expectsMediaDataInRealTime = false
        writer.add(audioIn)

        let nextAudio: () -> CMSampleBuffer?
        if audioTracks.isEmpty {
            // Phòng hờ BR-11: file trung gian không có track tiếng thì mp4 vẫn có track im lặng.
            let silence = SilenceSource(duration: duration)
            nextAudio = { silence.next() }
        } else {
            let audioOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: PCMReader.settings)
            audioOut.alwaysCopiesSampleData = false
            reader.add(audioOut)
            nextAudio = { audioOut.copyNextSampleBuffer() }
        }

        guard reader.startReading() else { throw MediaError.read(reader.error) }
        guard writer.startWriting() else { throw MediaError.write(writer.error) }
        writer.startSession(atSourceTime: .zero)

        async let videoDone: Void = pump(videoIn, next: { videoOut.copyNextSampleBuffer() },
                                         queue: DispatchQueue(label: "screenrec.mp4.video")) { _ in }
        async let audioDone: Void = pump(audioIn, next: nextAudio, queue: DispatchQueue(label: "screenrec.mp4.audio")) { t in
            if duration > 0 { progress(min(0.99, t / duration)) }
        }
        _ = await (videoDone, audioDone)

        if reader.status == .failed && !lenient {
            writer.cancelWriting()
            throw MediaError.read(reader.error)
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw MediaError.write(writer.error) }
        progress(1)
    }

    static func pump(_ input: AVAssetWriterInput, next: @escaping () -> CMSampleBuffer?, queue: DispatchQueue,
                     onTime: @escaping (Double) -> Void) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            input.requestMediaDataWhenReady(on: queue) {
                guard !finished else { return }
                while input.isReadyForMoreMediaData {
                    guard let sb = next() else {
                        finished = true
                        input.markAsFinished()
                        cont.resume()
                        return
                    }
                    onTime(CMSampleBufferGetPresentationTimeStamp(sb).seconds)
                    if !input.append(sb) {
                        finished = true
                        input.markAsFinished()
                        cont.resume()
                        return
                    }
                }
            }
        }
    }
}

/// Sinh buffer im lặng 1 giây cho tới hết `duration`.
final class SilenceSource {
    private let total: Int64
    private var position: Int64 = 0

    init(duration: Double) { total = Int64(max(0, duration) * 48_000) }

    func next() -> CMSampleBuffer? {
        guard position < total else { return nil }
        let n = Int(min(48_000, total - position))
        defer { position += Int64(n) }
        return try? AudioBufferFactory.silence(format: .canonical, start: CMTime(value: position, timescale: 48_000), frames: n)
    }
}
```

- [ ] **Step 6: Chạy test, thấy qua**

Run: `scripts/test.sh --filter Mp4ComposerTests`
Expected: PASS cả 3 test.

- [ ] **Step 7: Commit**

```bash
git add Sources/ScreenRecCore/Finalize/PCMReader.swift Sources/ScreenRecCore/Finalize/Mp4Composer.swift Tests/ScreenRecCoreTests/Mp4ComposerTests.swift Tests/ScreenRecCoreTests/Support/Synthetic.swift
git commit -m "feat: compose mp4 with passthrough video and mixed AAC" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 14: Mp3Exporter và Finalizer

**Files:**
- Create: `Sources/ScreenRecCore/Finalize/Mp3Exporter.swift`, `Sources/ScreenRecCore/Finalize/Finalizer.swift`, `Tests/ScreenRecCoreTests/FinalizerTests.swift`

**Interfaces:**
- Consumes: `LameEncoder` (Task 3), `OutputKind`, `OutputFile`, `OutputPlan` (Task 6), `PCMReader`, `Mp4Composer` (Task 13), `MediaProbe` (Task 12).
- Produces:
  - `enum Mp3Exporter` với `export(input:trackIndices:output:lenient:progress:) async throws`.
  - `struct SavedFile: Equatable { let kind: OutputKind; let url: URL; let bytes: Int64 }`.
  - `protocol Finalizing { func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] }`.
  - `struct Finalizer: Finalizing` (chạy tuần tự từng file theo thứ tự của plan; lỗi thì xóa các file đầu ra đã tạo và ném `FinalizeError`).
  - `struct FinalizeError: Error { let underlying: Error }`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/FinalizerTests.swift`:

```swift
import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct FinalizerTests {
    func makeFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func createsAllFilesWithMatchingDurations() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 3)
        let plan = OutputPlan.make(baseName: "ScreenRec test", folder: dir, exportMp3: true, hasMic: true)

        var steps: [Int] = []
        let saved = try await Finalizer().run(input: mov, plan: plan, lenient: false) { i, f in
            if f == 1 { steps.append(i) }
        }
        #expect(saved.map(\.kind) == [.mp4, .mp3Mix, .mp3System, .mp3Mic])
        #expect(steps == [0, 1, 2, 3])
        #expect(saved.allSatisfy { $0.bytes > 0 })
        for file in saved where file.kind != .mp4 {
            let audio = try AVAudioFile(forReading: file.url)
            #expect(audio.fileFormat.sampleRate == 48_000)
            #expect(audio.fileFormat.channelCount == 2)
            #expect(abs(Double(audio.length) / audio.processingFormat.sampleRate - 3.0) < 0.06)
        }
        let micOnly = try await Synthetic.readLeft(saved[3].url)[24_000..<72_000]
        #expect(Synthetic.power(micOnly, freq: 880) > 100 * Synthetic.power(micOnly, freq: 440))
    }

    @Test func withoutMicOnlyMp4AndSystemMp3() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 1, hasMic: false)
        let plan = OutputPlan.make(baseName: "A", folder: dir, exportMp3: true, hasMic: false)
        let saved = try await Finalizer().run(input: mov, plan: plan, lenient: false) { _, _ in }
        #expect(saved.map(\.url.lastPathComponent) == ["A.mp4", "A - tieng-he-thong.mp3"])
    }

    @Test func failureRemovesPartialOutputs() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let garbage = dir.appendingPathComponent("capture.mov")
        try Data([0, 1, 2, 3]).write(to: garbage)
        let plan = OutputPlan.make(baseName: "B", folder: dir, exportMp3: true, hasMic: true)
        await #expect(throws: FinalizeError.self) {
            _ = try await Finalizer().run(input: garbage, plan: plan, lenient: false) { _, _ in }
        }
        for f in plan { #expect(!FileManager.default.fileExists(atPath: f.url.path)) }
    }

    @Test func recoversTruncatedIntermediate() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        let crashed = dir.appendingPathComponent("crashed.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 6, snapshot: (at: 4, url: crashed))

        let duration = try #require(await MediaProbe.duration(of: crashed))
        #expect(duration >= 2)
        let plan = OutputPlan.make(baseName: "C", folder: dir, exportMp3: true, hasMic: true)
        let saved = try await Finalizer().run(input: crashed, plan: plan, lenient: true) { _, _ in }
        #expect(saved.count == 4)
        let mp4Duration = try await AVURLAsset(url: saved[0].url).load(.duration).seconds
        #expect(mp4Duration >= 2)
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter FinalizerTests`
Expected: lỗi biên dịch, chưa có `Finalizer`, `FinalizeError`.

- [ ] **Step 3: Viết Mp3Exporter.swift**

`Sources/ScreenRecCore/Finalize/Mp3Exporter.swift`:

```swift
import Foundation

public enum Mp3Exporter {
    /// Xuất mp3 stereo 48 kHz 192 kbps từ bản trộn các track `trackIndices` của file trung gian.
    public static func export(input: URL, trackIndices: [Int], output: URL, lenient: Bool = false,
                              progress: @escaping (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: output)
        guard FileManager.default.createFile(atPath: output.path, contents: nil) else { throw MediaError.write(nil) }
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let encoder = try LameEncoder()
        try await PCMReader.read(url: input, trackIndices: trackIndices, lenient: lenient, progress: progress) { chunk in
            try handle.write(contentsOf: try encoder.encode(interleaved: chunk))
        }
        try handle.write(contentsOf: try encoder.flush())
        let tag = encoder.lameTagFrame()
        if !tag.isEmpty {
            try handle.seek(toOffset: 0)
            try handle.write(contentsOf: tag)
        }
    }
}
```

- [ ] **Step 4: Viết Finalizer.swift**

`Sources/ScreenRecCore/Finalize/Finalizer.swift`:

```swift
import Foundation

public struct SavedFile: Equatable, Sendable {
    public let kind: OutputKind
    public let url: URL
    public let bytes: Int64

    public init(kind: OutputKind, url: URL, bytes: Int64) {
        self.kind = kind
        self.url = url
        self.bytes = bytes
    }
}

public struct FinalizeError: Error {
    public let underlying: Error
}

public protocol Finalizing {
    /// `progress(stepIndex, fraction)` được gọi từ luồng nền.
    func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile]
}

/// Từ file trung gian tạo các file trong `plan`, lần lượt: mp4 trước, rồi từng mp3 (FR-10).
public struct Finalizer: Finalizing {
    public init() {}

    public func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] {
        var saved: [SavedFile] = []
        do {
            for (i, file) in plan.enumerated() {
                progress(i, 0)
                switch file.kind {
                case .mp4:
                    try await Mp4Composer.compose(input: input, output: file.url, lenient: lenient) { progress(i, $0) }
                case .mp3Mix, .mp3System, .mp3Mic:
                    try await Mp3Exporter.export(input: input, trackIndices: file.kind.audioTracks ?? [0],
                                                 output: file.url, lenient: lenient) { progress(i, $0) }
                }
                let size = (try? FileManager.default.attributesOfItem(atPath: file.url.path)[.size] as? NSNumber)?.int64Value ?? 0
                saved.append(SavedFile(kind: file.kind, url: file.url, bytes: size))
                progress(i, 1)
            }
            return saved
        } catch {
            // BR-16: không để lại file dở. File trung gian vẫn còn để thử lại bằng khôi phục.
            for f in plan { try? FileManager.default.removeItem(at: f.url) }
            throw FinalizeError(underlying: error)
        }
    }
}
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter FinalizerTests`
Expected: PASS cả 4 test. Nếu `recoversTruncatedIntermediate` báo duration nhỏ hơn 2, tăng thời gian chờ trong `writeIntermediate` (800 ms) lên 1500 ms; file phân mảnh chỉ đọc được tới mảnh cuối đã ghi xong.

- [ ] **Step 6: Chạy toàn bộ test**

Run: `scripts/test.sh`
Expected: mọi test PASS.

- [ ] **Step 7: Commit**

```bash
git add Sources/ScreenRecCore/Finalize/Mp3Exporter.swift Sources/ScreenRecCore/Finalize/Finalizer.swift Tests/ScreenRecCoreTests/FinalizerTests.swift
git commit -m "feat: export mp3 tracks and finalize recordings" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---
### Task 15: Quyền, danh sách màn hình/cửa sổ, danh sách micro

**Files:**
- Create: `Sources/ScreenRecCore/System/Permissions.swift`, `Sources/ScreenRecCore/System/SourceCatalog.swift`, `Sources/ScreenRecCore/System/MicCatalog.swift`, `Tests/ScreenRecCoreTests/CatalogTests.swift`

**Interfaces:**
- Produces:
  - `enum MicPermission { case granted, denied, notDetermined }`; `@MainActor protocol PermissionsProviding: AnyObject` với `screenGranted: Bool`, `requestScreen() -> Bool`, `micPermission: MicPermission`, `requestMic() async -> Bool`, `openScreenSettings()`, `openMicSettings()`; `final class SystemPermissions`.
  - `struct DisplayItem: Identifiable, Hashable { id: UInt32; name: String; pixelWidth: Int; pixelHeight: Int; isMain: Bool; label: String }`.
  - `struct WindowItem: Identifiable, Hashable { id: UInt32; appName: String; title: String; bundleID: String?; label: String }`.
  - `enum WindowFilter { static func eligible(title:layer:bundleID:ownBundleID:) -> Bool; static func matches(_:query:) -> Bool }`.
  - `enum DisplaySelection { static func resolve(selected: UInt32?, available: [DisplayItem]) -> DisplayItem? }`.
  - `@MainActor protocol SourceCatalogProviding: AnyObject` với `displays() async throws -> [DisplayItem]`, `windows() async throws -> [WindowItem]`, `windowExists(_ id: UInt32) async -> Bool`; `final class SystemSourceCatalog`.
  - `struct MicItem: Identifiable, Hashable { id: String; name: String; isDefault: Bool; label: String }`.
  - `enum MicSelection { static func resolve(selected: String?, available: [MicItem]) -> MicItem? }`.
  - `@MainActor protocol MicCatalogProviding: AnyObject` với `microphones() -> [MicItem]`, `onChange: (() -> Void)?`; `final class SystemMicCatalog`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/CatalogTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct CatalogTests {
    let zoom = WindowItem(id: 1, appName: "Zoom", title: "Phỏng vấn ứng viên", bundleID: "us.zoom.xos")
    let chrome = WindowItem(id: 2, appName: "Google Chrome", title: "Họp sprint review", bundleID: "com.google.Chrome")

    @Test func windowLabel() {
        #expect(zoom.label == "Zoom · Phỏng vấn ứng viên")
    }

    @Test func eligibleWindows() {
        #expect(WindowFilter.eligible(title: "Doc", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "  ", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: nil, layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "Menu", layer: 25, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "ScreenRec", layer: 0, bundleID: "me", ownBundleID: "me"))
    }

    @Test func filterIgnoresCaseAndDiacritics() {
        #expect(WindowFilter.matches(zoom, query: ""))
        #expect(WindowFilter.matches(zoom, query: "zoom"))
        #expect(WindowFilter.matches(zoom, query: "phong van"))
        #expect(WindowFilter.matches(chrome, query: "SPRINT"))
        #expect(!WindowFilter.matches(chrome, query: "zoom"))
    }

    @Test func displaySelectionFallsBackToMain() {
        let main = DisplayItem(id: 1, name: "Màn hình tích hợp", pixelWidth: 3024, pixelHeight: 1964, isMain: true)
        let ext = DisplayItem(id: 7, name: "DELL U2723QE", pixelWidth: 3840, pixelHeight: 2160, isMain: false)
        #expect(main.label == "Màn hình tích hợp · 3024 × 1964")
        #expect(DisplaySelection.resolve(selected: 7, available: [main, ext]) == ext)
        #expect(DisplaySelection.resolve(selected: 9, available: [ext, main]) == main)
        #expect(DisplaySelection.resolve(selected: nil, available: [ext]) == ext)
        #expect(DisplaySelection.resolve(selected: nil, available: []) == nil)
    }

    @Test func micSelectionFallsBackToDefault() {
        let builtIn = MicItem(id: "BuiltIn", name: "MacBook Pro Microphone", isDefault: true)
        let airpods = MicItem(id: "AirPods", name: "AirPods Pro", isDefault: false)
        #expect(builtIn.label == "MacBook Pro Microphone (mặc định)")
        #expect(airpods.label == "AirPods Pro")
        #expect(MicSelection.resolve(selected: "AirPods", available: [builtIn, airpods]) == airpods)
        #expect(MicSelection.resolve(selected: "Gone", available: [airpods, builtIn]) == builtIn)
        #expect(MicSelection.resolve(selected: nil, available: [airpods]) == airpods)
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter CatalogTests`
Expected: lỗi biên dịch, chưa có `WindowItem`.

- [ ] **Step 3: Viết Permissions.swift**

`Sources/ScreenRecCore/System/Permissions.swift`:

```swift
import AppKit
import AVFoundation
import CoreGraphics

public enum MicPermission: Sendable { case granted, denied, notDetermined }

@MainActor
public protocol PermissionsProviding: AnyObject {
    var screenGranted: Bool { get }
    func requestScreen() -> Bool
    var micPermission: MicPermission { get }
    func requestMic() async -> Bool
    func openScreenSettings()
    func openMicSettings()
}

@MainActor
public final class SystemPermissions: PermissionsProviding {
    public init() {}

    public var screenGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Lần đầu hiện hộp xin quyền của macOS. macOS chỉ hiện hộp này một lần.
    public func requestScreen() -> Bool { CGRequestScreenCaptureAccess() }

    public var micPermission: MicPermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    public func requestMic() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    public func openScreenSettings() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") }
    public func openMicSettings() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") }

    private func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
```

- [ ] **Step 4: Viết SourceCatalog.swift**

`Sources/ScreenRecCore/System/SourceCatalog.swift`:

```swift
import AppKit
import ScreenCaptureKit

public struct DisplayItem: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let name: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isMain: Bool

    public init(id: UInt32, name: String, pixelWidth: Int, pixelHeight: Int, isMain: Bool) {
        self.id = id
        self.name = name
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isMain = isMain
    }

    public var label: String { "\(name) · \(pixelWidth) × \(pixelHeight)" }
}

public struct WindowItem: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let appName: String
    public let title: String
    public let bundleID: String?

    public init(id: UInt32, appName: String, title: String, bundleID: String?) {
        self.id = id
        self.appName = appName
        self.title = title
        self.bundleID = bundleID
    }

    public var label: String { "\(appName) · \(title)" }
}

public enum WindowFilter {
    /// BR-05: bỏ cửa sổ của ScreenRec, cửa sổ không tiêu đề và cửa sổ không ở lớp thường (menu, Dock).
    public static func eligible(title: String?, layer: Int, bundleID: String?, ownBundleID: String?) -> Bool {
        guard layer == 0 else { return false }
        guard let t = title, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if let bundleID, let ownBundleID, bundleID == ownBundleID { return false }
        return true
    }

    /// Badge 11: lọc theo tên app và tiêu đề, không phân biệt hoa thường và dấu.
    public static func matches(_ item: WindowItem, query: String) -> Bool {
        let q = fold(query.trimmingCharacters(in: .whitespaces))
        return q.isEmpty || fold(item.label).contains(q)
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "vi_VN"))
    }
}

public enum DisplaySelection {
    /// Màn hình đang chọn bị rút thì quay về màn hình chính (badge 10).
    public static func resolve(selected: UInt32?, available: [DisplayItem]) -> DisplayItem? {
        if let selected, let hit = available.first(where: { $0.id == selected }) { return hit }
        return available.first(where: \.isMain) ?? available.first
    }
}

@MainActor
public protocol SourceCatalogProviding: AnyObject {
    func displays() async throws -> [DisplayItem]
    func windows() async throws -> [WindowItem]
    func windowExists(_ id: UInt32) async -> Bool
}

@MainActor
public final class SystemSourceCatalog: SourceCatalogProviding {
    public init() {}

    public func displays() async throws -> [DisplayItem] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let mainID = CGMainDisplayID()
        return content.displays.map { d in
            let mode = CGDisplayCopyDisplayMode(d.displayID)
            return DisplayItem(id: d.displayID, name: Self.name(of: d.displayID),
                               pixelWidth: mode?.pixelWidth ?? d.width, pixelHeight: mode?.pixelHeight ?? d.height,
                               isMain: d.displayID == mainID)
        }
        .sorted { $0.isMain && !$1.isMain }
    }

    public func windows() async throws -> [WindowItem] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let own = Bundle.main.bundleIdentifier
        return content.windows
            .filter { WindowFilter.eligible(title: $0.title, layer: $0.windowLayer,
                                            bundleID: $0.owningApplication?.bundleIdentifier, ownBundleID: own) }
            .map { WindowItem(id: $0.windowID, appName: $0.owningApplication?.applicationName ?? "",
                              title: $0.title ?? "", bundleID: $0.owningApplication?.bundleIdentifier) }
            .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    public func windowExists(_ id: UInt32) async -> Bool {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return true }
        return content.windows.contains { $0.windowID == id }
    }

    private static func name(of id: CGDirectDisplayID) -> String {
        if CGDisplayIsBuiltin(id) != 0 { return "Màn hình tích hợp" }
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let screen = NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == id }
        return screen?.localizedName ?? "Màn hình \(id)"
    }
}
```

- [ ] **Step 5: Viết MicCatalog.swift**

`Sources/ScreenRecCore/System/MicCatalog.swift`:

```swift
import AVFoundation
import Foundation

public struct MicItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let isDefault: Bool

    public init(id: String, name: String, isDefault: Bool) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }

    public var label: String { isDefault ? "\(name) (mặc định)" : name }
}

public enum MicSelection {
    /// Micro đã chọn còn cắm thì giữ, không thì về micro mặc định của macOS (badge 15).
    public static func resolve(selected: String?, available: [MicItem]) -> MicItem? {
        if let selected, let hit = available.first(where: { $0.id == selected }) { return hit }
        return available.first(where: \.isDefault) ?? available.first
    }
}

@MainActor
public protocol MicCatalogProviding: AnyObject {
    func microphones() -> [MicItem]
    var onChange: (() -> Void)? { get set }
}

@MainActor
public final class SystemMicCatalog: MicCatalogProviding {
    public var onChange: (() -> Void)?
    private var tokens: [NSObjectProtocol] = []

    public init() {
        let center = NotificationCenter.default
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onChange?() }
            })
        }
    }

    public func microphones() -> [MicItem] {
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
        let defaultID = AVCaptureDevice.default(for: .audio)?.uniqueID
        return session.devices
            .map { MicItem(id: $0.uniqueID, name: $0.localizedName, isDefault: $0.uniqueID == defaultID) }
            .sorted { $0.isDefault && !$1.isDefault }
    }
}
```

- [ ] **Step 6: Chạy test, thấy qua**

Run: `scripts/test.sh --filter CatalogTests`
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add Sources/ScreenRecCore/System Tests/ScreenRecCoreTests/CatalogTests.swift
git commit -m "feat: list displays, windows and microphones" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 16: CaptureEngine (ScreenCaptureKit) và RecordingSession

**Files:**
- Create: `Sources/ScreenRecCore/Recording/CaptureEngine.swift`, `Sources/ScreenRecCore/Recording/RecordingSession.swift`, `Tests/ScreenRecCoreTests/RecordingSessionTests.swift`

**Interfaces:**
- Consumes: `Quality` (Task 4), `MediaTrack`, `TimelineMapper` (Task 8), `IntermediateWriter`, `WriterConfig` (Task 11), `MediaProbe` (Task 12).
- Produces:
  - `enum CaptureTarget: Equatable { case display(UInt32), window(UInt32) }` với `isWindow: Bool`.
  - `struct CaptureRequest: Equatable { target; quality; showsCursor; micDeviceID: String? }`.
  - `struct VideoGeometry: Equatable { width; height; fps }`.
  - `enum CaptureStopReason: Equatable { case sourceGone, failed(String) }`; `enum CaptureError: Error, Equatable { case sourceNotFound }`.
  - `protocol CaptureSink: AnyObject { captureDidOutputVideo(_:); captureDidOutputAudio(_:track:); captureDidStop(_:) }`.
  - `protocol CaptureEngine: AnyObject { var sink: CaptureSink? { get set }; prepare(_:) async throws -> VideoGeometry; start(queue:) async throws; stop() async }`; `final class ScreenCaptureEngine: CaptureEngine`.
  - `protocol RecordingSessionProtocol: AnyObject { var hasMic: Bool { get }; var onStop: ((CaptureStopReason) -> Void)? { get set }; start(_:) async throws; pause(); resume(); setMicMuted(_:); stop() async throws }`; `final class RecordingSession` với `init(engine:movieURL:hostClock:offline:)`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/RecordingSessionTests.swift`:

```swift
import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

final class FakeEngine: CaptureEngine {
    weak var sink: CaptureSink?
    var queue: DispatchQueue?
    var prepared: CaptureRequest?
    var stopped = false

    func prepare(_ request: CaptureRequest) async throws -> VideoGeometry {
        prepared = request
        return VideoGeometry(width: 320, height: 240, fps: 30)
    }

    func start(queue: DispatchQueue) async throws { self.queue = queue }
    func stop() async { stopped = true }

    func emitVideo(host: Double) {
        queue!.sync { sink!.captureDidOutputVideo(Synthetic.videoFrame(pts: CMTime(seconds: host, preferredTimescale: 48_000))) }
    }

    func emitAudio(host: Double, track: MediaTrack) {
        let start = Int(host * 48_000)
        queue!.sync {
            sink!.captureDidOutputAudio(Synthetic.sine(440, startFrame: start, frames: 1_600, pts: CMTime(value: CMTimeValue(start), timescale: 48_000)),
                                        track: track)
        }
    }
}

final class HostClock {
    var now = 1_000.0
}

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct RecordingSessionTests {
    @Test func pausedSegmentIsCutFromFile() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let clock = HostClock()
        let session = RecordingSession(engine: engine, movieURL: url, hostClock: { clock.now }, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: "BuiltIn"))
        #expect(session.hasMic)
        #expect(engine.prepared?.micDeviceID == "BuiltIn")

        for i in 0..<60 {
            let host = 1_000 + Double(i) / 30
            if i == 15 { clock.now = host; session.pause() }
            if i == 45 { clock.now = host; session.resume() }
            engine.emitVideo(host: host)
            engine.emitAudio(host: host, track: .system)
            engine.emitAudio(host: host, track: .mic)
        }
        try await session.stop()
        #expect(engine.stopped)
        let duration = try #require(await MediaProbe.duration(of: url))
        #expect(abs(duration - 1.0) < 0.1)
    }

    @Test func engineStopIsForwardedOnMainQueue() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let session = RecordingSession(engine: engine, movieURL: url, offline: true)
        try await session.start(CaptureRequest(target: .window(5), quality: .standard, showsCursor: false, micDeviceID: nil))
        #expect(!session.hasMic)
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            session.onStop = { reason in
                #expect(Thread.isMainThread)
                #expect(reason == .sourceGone)
                cont.resume()
            }
            engine.queue!.async { engine.sink!.captureDidStop(.sourceGone) }
        }
        engine.emitVideo(host: 1)
        try await session.stop()
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter RecordingSessionTests`
Expected: lỗi biên dịch, chưa có `CaptureEngine`, `RecordingSession`.

- [ ] **Step 3: Viết CaptureEngine.swift**

`Sources/ScreenRecCore/Recording/CaptureEngine.swift`:

```swift
import CoreMedia
import Foundation
import ScreenCaptureKit

public enum CaptureTarget: Equatable, Sendable {
    case display(UInt32)
    case window(UInt32)

    public var isWindow: Bool {
        if case .window = self { return true }
        return false
    }
}

public struct CaptureRequest: Equatable, Sendable {
    public var target: CaptureTarget
    public var quality: Quality
    public var showsCursor: Bool
    /// nil là không ghi mic.
    public var micDeviceID: String?

    public init(target: CaptureTarget, quality: Quality, showsCursor: Bool, micDeviceID: String?) {
        self.target = target
        self.quality = quality
        self.showsCursor = showsCursor
        self.micDeviceID = micDeviceID
    }
}

public struct VideoGeometry: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let fps: Int
}

public enum CaptureStopReason: Equatable, Sendable {
    case sourceGone
    case failed(String)
}

public enum CaptureError: Error, Equatable {
    case sourceNotFound
}

/// Nhận buffer trên hàng đợi truyền vào `CaptureEngine.start(queue:)`.
public protocol CaptureSink: AnyObject {
    func captureDidOutputVideo(_ sb: CMSampleBuffer)
    func captureDidOutputAudio(_ sb: CMSampleBuffer, track: MediaTrack)
    func captureDidStop(_ reason: CaptureStopReason)
}

public protocol CaptureEngine: AnyObject {
    var sink: CaptureSink? { get set }
    /// Dựng filter và cấu hình, chưa chạy stream. Trả kích thước video sẽ ghi.
    func prepare(_ request: CaptureRequest) async throws -> VideoGeometry
    func start(queue: DispatchQueue) async throws
    func stop() async
}

public final class ScreenCaptureEngine: NSObject, CaptureEngine, SCStreamOutput, SCStreamDelegate {
    public weak var sink: CaptureSink?
    private var filter: SCContentFilter?
    private var configuration: SCStreamConfiguration?
    private var stream: SCStream?
    private var hasMic = false

    public override init() { super.init() }

    public func prepare(_ request: CaptureRequest) async throws -> VideoGeometry {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let filter: SCContentFilter
        switch request.target {
        case .display(let id):
            guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.sourceNotFound }
            // BR-06: cửa sổ ScreenRec không có trong video.
            let mine = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
        case .window(let id):
            guard let window = content.windows.first(where: { $0.windowID == id }) else { throw CaptureError.sourceNotFound }
            filter = SCContentFilter(desktopIndependentWindow: window)
        }
        let scale = CGFloat(filter.pointPixelScale)
        let size = request.quality.outputSize(sourceWidth: Int(filter.contentRect.width * scale),
                                              sourceHeight: Int(filter.contentRect.height * scale))
        let cfg = SCStreamConfiguration()
        cfg.width = size.width
        cfg.height = size.height
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(request.quality.fps))
        cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        cfg.queueDepth = 6
        cfg.showsCursor = request.showsCursor
        cfg.capturesAudio = true
        cfg.excludesCurrentProcessAudio = true
        cfg.sampleRate = 48_000
        cfg.channelCount = 2
        if let mic = request.micDeviceID {
            cfg.captureMicrophone = true
            cfg.microphoneCaptureDeviceID = mic
        }
        self.filter = filter
        self.configuration = cfg
        hasMic = request.micDeviceID != nil
        return VideoGeometry(width: size.width, height: size.height, fps: request.quality.fps)
    }

    public func start(queue: DispatchQueue) async throws {
        guard let filter, let configuration else { throw CaptureError.sourceNotFound }
        let s = SCStream(filter: filter, configuration: configuration, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        if hasMic { try s.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue) }
        try await s.startCapture()
        stream = s
    }

    public func stop() async {
        try? await stream?.stopCapture()
        stream = nil
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sb.isValid else { return }
        switch type {
        case .screen:
            // Bỏ khung hình trống (màn hình không đổi): chỉ ghi khung có trạng thái complete.
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = attachments.first?[.status] as? Int,
                  SCFrameStatus(rawValue: raw) == .complete else { return }
            sink?.captureDidOutputVideo(sb)
        case .audio:
            sink?.captureDidOutputAudio(sb, track: .system)
        case .microphone:
            sink?.captureDidOutputAudio(sb, track: .mic)
        @unknown default:
            break
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        sink?.captureDidStop(.failed(error.localizedDescription))
    }
}
```

- [ ] **Step 4: Viết RecordingSession.swift**

`Sources/ScreenRecCore/Recording/RecordingSession.swift`:

```swift
import CoreMedia
import Foundation

public protocol RecordingSessionProtocol: AnyObject {
    var hasMic: Bool { get }
    /// Gọi trên main queue khi stream tự dừng (nguồn mất, lỗi).
    var onStop: ((CaptureStopReason) -> Void)? { get set }
    func start(_ request: CaptureRequest) async throws
    func pause()
    func resume()
    func setMicMuted(_ muted: Bool)
    func stop() async throws
}

/// Nối CaptureEngine với TimelineMapper và IntermediateWriter. Mọi buffer và lệnh đi qua một hàng đợi nối tiếp.
public final class RecordingSession: RecordingSessionProtocol, CaptureSink {
    public private(set) var hasMic = false
    public var onStop: ((CaptureStopReason) -> Void)?

    private let engine: CaptureEngine
    private let movieURL: URL
    private let hostClock: () -> Double
    private let offline: Bool
    private let queue = DispatchQueue(label: "io.github.sonvh33.screenrec.capture")
    private var mapper = TimelineMapper(hasMic: false)
    private var writer: IntermediateWriter?

    /// `offline: true` chỉ dùng trong test: writer chờ input sẵn sàng thay vì bỏ buffer.
    public init(engine: CaptureEngine, movieURL: URL,
                hostClock: @escaping () -> Double = { CMClockGetTime(CMClockGetHostTimeClock()).seconds },
                offline: Bool = false) {
        self.engine = engine
        self.movieURL = movieURL
        self.hostClock = hostClock
        self.offline = offline
    }

    public func start(_ request: CaptureRequest) async throws {
        hasMic = request.micDeviceID != nil
        engine.sink = self
        let g = try await engine.prepare(request)
        let w = try IntermediateWriter(config: WriterConfig(
            url: movieURL, width: g.width, height: g.height, fps: g.fps,
            videoBitrate: request.quality.videoBitrate(width: g.width, height: g.height),
            hasMic: hasMic, realTime: !offline))
        try w.start()
        let mic = hasMic
        queue.sync {
            mapper = TimelineMapper(hasMic: mic)
            writer = w
        }
        try await engine.start(queue: queue)
    }

    public func pause() {
        let t = hostClock()
        queue.async { self.mapper.pause(at: t) }
    }

    public func resume() {
        let t = hostClock()
        queue.async { self.mapper.resume(at: t) }
    }

    public func setMicMuted(_ muted: Bool) {
        queue.async { self.mapper.setMicMuted(muted) }
    }

    public func stop() async throws {
        await engine.stop()
        let w: IntermediateWriter? = queue.sync {
            defer { writer = nil }
            return writer
        }
        try await w?.finish()
    }

    // MARK: CaptureSink (chạy trên `queue`)

    public func captureDidOutputVideo(_ sb: CMSampleBuffer) {
        guard let writer else { return }
        let host = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        guard case let .write(t, _) = mapper.map(.video, hostTime: host) else { return }
        writer.appendVideo(sb, at: t, wait: offline)
        writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5, wait: offline)
    }

    public func captureDidOutputAudio(_ sb: CMSampleBuffer, track: MediaTrack) {
        guard let writer else { return }
        let host = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        guard case let .write(t, silence) = mapper.map(track, hostTime: host) else { return }
        writer.appendAudio(sb, track: track, at: t, silence: silence, wait: offline)
    }

    public func captureDidStop(_ reason: CaptureStopReason) {
        DispatchQueue.main.async { self.onStop?(reason) }
    }
}
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter RecordingSessionTests`
Expected: PASS cả 2 test.

- [ ] **Step 6: Commit**

```bash
git add Sources/ScreenRecCore/Recording/CaptureEngine.swift Sources/ScreenRecCore/Recording/RecordingSession.swift Tests/ScreenRecCoreTests/RecordingSessionTests.swift
git commit -m "feat: capture screen, system audio and mic into intermediate file" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 17: AppModel phần 1: khởi động, cài đặt lần đầu, lựa chọn, kiểm tra BR-04

**Files:**
- Create: `Sources/ScreenRecCore/App/AppEnvironment.swift`, `Sources/ScreenRecCore/App/AppModel.swift`, `Tests/ScreenRecCoreTests/Support/Fakes.swift`, `Tests/ScreenRecCoreTests/AppModelSetupTests.swift`

**Interfaces:**
- Consumes: mọi thứ từ Task 4 đến 16.
- Produces:
  - `@MainActor struct AppEnvironment` (xem code) và `static func live(dialogs:) -> AppEnvironment`.
  - `enum Phase: Equatable { case launching, setup, ready, starting, recording, paused, finalizing, saved }`.
  - `struct FinalizeStatus`, `struct SavedResult` (xem code).
  - `@MainActor @Observable final class AppModel` với các thuộc tính và hàm ở code dưới. Hàm cho giao diện: `launch()`, `refreshPermissions()`, `requestScreenPermission()`, `requestMicPermission()`, `openMicSettings()`, `chooseFolder(_:)`, `finishSetup()`, `refreshSources()`, `refreshMics()`, `refreshWindows()`, `selectWindow(_:)`, `setMicEnabled(_:)`, `refreshDisk()`, `startTapped()`, `elapsed(at:)`.
  - Test support: `Harness`, `makeHarness(...)`, các fake.

- [ ] **Step 1: Viết AppEnvironment.swift**

`Sources/ScreenRecCore/App/AppEnvironment.swift`:

```swift
import AppKit
import Foundation

/// Mọi phụ thuộc của AppModel, thay được bằng bản giả trong test.
@MainActor
public struct AppEnvironment {
    public var settings: Settings
    public var permissions: PermissionsProviding
    public var sources: SourceCatalogProviding
    public var mics: MicCatalogProviding
    public var disk: DiskSpaceProviding
    public var dialogs: DialogPresenting
    public var finalizer: Finalizing
    public var makeSession: (URL) -> RecordingSessionProtocol
    public var probeDuration: (URL) async -> Double?
    public var folderCheck: (URL) -> Bool
    public var now: () -> Date
    public var openURL: (URL) -> Void
    public var reveal: ([URL]) -> Void

    public init(settings: Settings, permissions: PermissionsProviding, sources: SourceCatalogProviding,
                mics: MicCatalogProviding, disk: DiskSpaceProviding, dialogs: DialogPresenting, finalizer: Finalizing,
                makeSession: @escaping (URL) -> RecordingSessionProtocol, probeDuration: @escaping (URL) async -> Double?,
                folderCheck: @escaping (URL) -> Bool, now: @escaping () -> Date,
                openURL: @escaping (URL) -> Void, reveal: @escaping ([URL]) -> Void) {
        self.settings = settings
        self.permissions = permissions
        self.sources = sources
        self.mics = mics
        self.disk = disk
        self.dialogs = dialogs
        self.finalizer = finalizer
        self.makeSession = makeSession
        self.probeDuration = probeDuration
        self.folderCheck = folderCheck
        self.now = now
        self.openURL = openURL
        self.reveal = reveal
    }

    public static func live(dialogs: DialogPresenting) -> AppEnvironment {
        AppEnvironment(
            settings: Settings(defaults: .standard),
            permissions: SystemPermissions(),
            sources: SystemSourceCatalog(),
            mics: SystemMicCatalog(),
            disk: SystemDiskSpace(),
            dialogs: dialogs,
            finalizer: Finalizer(),
            makeSession: { RecordingSession(engine: ScreenCaptureEngine(), movieURL: $0) },
            probeDuration: { await MediaProbe.duration(of: $0) },
            folderCheck: FolderCheck.ensureWritable,
            now: Date.init,
            openURL: { _ = NSWorkspace.shared.open($0) },
            reveal: { NSWorkspace.shared.activateFileViewerSelecting($0) }
        )
    }
}
```

- [ ] **Step 2: Viết fake cho test**

`Tests/ScreenRecCoreTests/Support/Fakes.swift`:

```swift
import Foundation
@testable import ScreenRecCore

@MainActor final class FakePermissions: PermissionsProviding {
    var screenGranted: Bool
    var micPermission: MicPermission
    var micAnswer = true
    var requestScreenCount = 0
    var openScreenCount = 0
    var openMicCount = 0

    init(screen: Bool, mic: MicPermission) {
        screenGranted = screen
        micPermission = mic
    }

    func requestScreen() -> Bool { requestScreenCount += 1; return screenGranted }
    func requestMic() async -> Bool { micPermission = micAnswer ? .granted : .denied; return micAnswer }
    func openScreenSettings() { openScreenCount += 1 }
    func openMicSettings() { openMicCount += 1 }
}

@MainActor final class FakeSources: SourceCatalogProviding {
    var displayList: [DisplayItem]
    var windowList: [WindowItem]
    var existingWindows: Set<UInt32>

    init(displays: [DisplayItem], windows: [WindowItem]) {
        displayList = displays
        windowList = windows
        existingWindows = Set(windows.map(\.id))
    }

    func displays() async throws -> [DisplayItem] { displayList }
    func windows() async throws -> [WindowItem] { windowList }
    func windowExists(_ id: UInt32) async -> Bool { existingWindows.contains(id) }
}

@MainActor final class FakeMics: MicCatalogProviding {
    var items: [MicItem]
    var onChange: (() -> Void)?
    init(_ items: [MicItem]) { self.items = items }
    func microphones() -> [MicItem] { items }
}

final class FakeDisk: DiskSpaceProviding {
    var bytes: Int64?
    init(_ bytes: Int64?) { self.bytes = bytes }
    func freeBytes(at url: URL) -> Int64? { bytes }
}

@MainActor final class FakeDialogs: DialogPresenting {
    var answers: [DialogChoice]
    var asked: [DialogKind] = []
    init(_ answers: [DialogChoice] = []) { self.answers = answers }
    func ask(_ kind: DialogKind) async -> DialogChoice {
        asked.append(kind)
        return answers.isEmpty ? .primary : answers.removeFirst()
    }
}

final class FakeFinalizer: Finalizing {
    var plans: [[OutputFile]] = []
    var lenients: [Bool] = []
    var error: Error?

    func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] {
        plans.append(plan)
        lenients.append(lenient)
        if let error { throw error }
        for i in plan.indices { progress(i, 1) }
        return plan.map { SavedFile(kind: $0.kind, url: $0.url, bytes: 1_000) }
    }
}

final class FakeSession: RecordingSessionProtocol {
    var hasMic = false
    var onStop: ((CaptureStopReason) -> Void)?
    var startError: Error?
    var stopError: Error?
    var requests: [CaptureRequest] = []
    var calls: [String] = []

    func start(_ request: CaptureRequest) async throws {
        requests.append(request)
        hasMic = request.micDeviceID != nil
        if let startError { throw startError }
    }

    func pause() { calls.append("pause") }
    func resume() { calls.append("resume") }
    func setMicMuted(_ muted: Bool) { calls.append("mute:\(muted)") }
    func stop() async throws {
        calls.append("stop")
        if let stopError { throw stopError }
    }
}

final class Box<T> {
    var value: T
    init(_ value: T) { self.value = value }
}

@MainActor
struct Harness {
    let model: AppModel
    let settings: Settings
    let permissions: FakePermissions
    let sources: FakeSources
    let mics: FakeMics
    let disk: FakeDisk
    let dialogs: FakeDialogs
    let finalizer: FakeFinalizer
    let folder: URL
    let now: Box<Date>
    let sessions: Box<[FakeSession]>
    let folderWritable: Box<Bool>
    let opened: Box<[URL]>
    let nextStartError: Box<Error?>

    var session: FakeSession? { sessions.value.last }
    func advance(_ seconds: TimeInterval) { now.value = now.value.addingTimeInterval(seconds) }
}

let builtInDisplay = DisplayItem(id: 1, name: "Màn hình tích hợp", pixelWidth: 3024, pixelHeight: 1964, isMain: true)
let builtInMic = MicItem(id: "BuiltIn", name: "MacBook Pro Microphone", isDefault: true)
let zoomWindow = WindowItem(id: 42, appName: "Zoom", title: "Phỏng vấn ứng viên", bundleID: "us.zoom.xos")

@MainActor
func makeHarness(setUp: Bool = true, screen: Bool = true, mic: MicPermission = .granted,
                 freeBytes: Int64? = 50_000_000_000, dialogAnswers: [DialogChoice] = []) -> Harness {
    let defaults = UserDefaults(suiteName: "screenrec-model-\(UUID().uuidString)")!
    let settings = Settings(defaults: defaults)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("model-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    settings.saveFolder = folder
    settings.isSetUp = setUp
    let permissions = FakePermissions(screen: screen, mic: mic)
    let sources = FakeSources(displays: [builtInDisplay], windows: [zoomWindow])
    let mics = FakeMics([builtInMic])
    let disk = FakeDisk(freeBytes)
    let dialogs = FakeDialogs(dialogAnswers)
    let finalizer = FakeFinalizer()
    let now = Box(Date(timeIntervalSince1970: 1_797_431_405))
    let sessions = Box<[FakeSession]>([])
    let writable = Box(true)
    let opened = Box<[URL]>([])
    let nextStartError = Box<Error?>(nil)
    let env = AppEnvironment(
        settings: settings, permissions: permissions, sources: sources, mics: mics, disk: disk, dialogs: dialogs,
        finalizer: finalizer,
        makeSession: { _ in
            let s = FakeSession()
            s.startError = nextStartError.value
            nextStartError.value = nil
            sessions.value.append(s)
            return s
        },
        probeDuration: { _ in 125 },
        folderCheck: { _ in writable.value },
        now: { now.value },
        openURL: { opened.value.append($0) },
        reveal: { opened.value.append(contentsOf: $0) })
    return Harness(model: AppModel(env: env), settings: settings, permissions: permissions, sources: sources, mics: mics,
                   disk: disk, dialogs: dialogs, finalizer: finalizer, folder: folder, now: now, sessions: sessions,
                   folderWritable: writable, opened: opened, nextStartError: nextStartError)
}
```

- [ ] **Step 3: Viết test thất bại**

`Tests/ScreenRecCoreTests/AppModelSetupTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@MainActor
@Suite struct AppModelSetupTests {
    @Test func firstLaunchShowsSetup() async {
        let h = makeHarness(setUp: false)
        await h.model.launch()
        #expect(h.model.phase == .setup)
        #expect(h.model.saveFolder == h.folder)
    }

    @Test func laterLaunchGoesStraightToReady() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(h.model.phase == .ready)
        #expect(h.model.displays == [builtInDisplay])
        #expect(h.model.selectedDisplayID == 1)
        #expect(h.model.selectedMicID == "BuiltIn")
        #expect(h.model.diskLine == "Còn 50 GB trống · khoảng 41 giờ ở mức Tiêu chuẩn")
        #expect(h.model.showDisplayPicker == false)
    }

    @Test func finishSetupPersists() async {
        let h = makeHarness(setUp: false)
        await h.model.launch()
        h.model.finishSetup()
        #expect(h.model.phase == .ready)
        #expect(h.settings.isSetUp)
        #expect(h.settings.saveFolder == h.folder)
    }

    @Test func unwritableFolderShowsBR01Message() async {
        let h = makeHarness()
        await h.model.launch()
        h.folderWritable.value = false
        #expect(!h.model.chooseFolder(URL(fileURLWithPath: "/Volumes/Gone")))
        #expect(h.model.folderError == "Không ghi được vào thư mục này. Chọn thư mục khác.")
        #expect(h.model.saveFolder == h.folder)
    }

    @Test func screenPermissionAsksOnceThenOpensSettings() async {
        let h = makeHarness(screen: false)
        await h.model.launch()
        h.model.requestScreenPermission()
        h.model.requestScreenPermission()
        #expect(h.permissions.requestScreenCount == 1)
        #expect(h.permissions.openScreenCount == 1)
    }

    @Test func choicesArePersisted() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.quality = .high
        h.model.sourceKind = .window
        h.model.showsCursor = false
        h.model.exportMp3 = false
        #expect(h.settings.quality == .high)
        #expect(h.settings.sourceKind == .window)
        #expect(h.settings.showsCursor == false)
        #expect(h.settings.exportMp3 == false)
        #expect(h.model.diskLine == "Còn 50 GB trống · khoảng 12 giờ ở mức Nét")
    }

    @Test func deniedMicLocksSwitchOff() async {
        let h = makeHarness(mic: .denied)
        await h.model.launch()
        #expect(h.model.micSwitchOn == false)
        #expect(h.model.micToggleEnabled == false)
        await h.model.setMicEnabled(true)
        #expect(h.model.micEnabled == false)
    }

    @Test func undeterminedMicAsksWhenTurnedOn() async {
        let h = makeHarness(mic: .notDetermined)
        await h.model.launch()
        await h.model.setMicEnabled(false)
        await h.model.setMicEnabled(true)
        #expect(h.model.micEnabled)
        #expect(h.model.micPermission == .granted)
    }

    // BR-04: thứ tự kiểm tra, dừng ở lỗi đầu tiên.

    @Test func missingScreenPermissionComesFirst() async {
        let h = makeHarness(screen: false, dialogAnswers: [.primary])
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.startTapped()
        #expect(h.dialogs.asked == [.noScreenPermission])
        #expect(h.permissions.openScreenCount == 1)
        #expect(h.model.windowError == nil)
        #expect(h.model.phase == .ready)
        #expect(h.sessions.value.isEmpty)
    }

    @Test func windowModeRequiresAWindow() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.startTapped()
        #expect(h.model.windowError == "Chọn cửa sổ cần ghi.")
        #expect(h.sessions.value.isEmpty)
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        #expect(h.model.windowError == nil)
    }

    @Test func folderCheckedBeforeDisk() async {
        let h = makeHarness(freeBytes: 1_000_000_000)
        await h.model.launch()
        h.folderWritable.value = false
        await h.model.startTapped()
        #expect(h.model.folderError == "Không ghi được vào thư mục này. Chọn thư mục khác.")
        #expect(h.dialogs.asked.isEmpty)
    }

    @Test func lowDiskCancelKeepsReady() async {
        let h = makeHarness(freeBytes: 1_600_000_000, dialogAnswers: [.primary])
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.dialogs.asked == [.lowDisk(freeBytes: 1_600_000_000)])
        #expect(h.model.phase == .ready)
        #expect(h.sessions.value.isEmpty)
    }

    @Test func lowDiskContinueStartsRecording() async {
        let h = makeHarness(freeBytes: 1_600_000_000, dialogAnswers: [.secondary])
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
    }

    @Test func happyPathStartsSessionWithChoices() async throws {
        let h = makeHarness()
        await h.model.launch()
        h.model.showsCursor = false
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        let request = try #require(h.session?.requests.first)
        #expect(request == CaptureRequest(target: .display(1), quality: .standard, showsCursor: false, micDeviceID: "BuiltIn"))
        #expect(h.model.recordingInfo == "Màn hình tích hợp · Tiêu chuẩn · mp3 bật")
        #expect(h.model.micStatusTitle == "Mic: đang thu tiếng")
        let tmp = h.folder.appendingPathComponent(".screenrec-tmp")
        #expect((try? FileManager.default.contentsOfDirectory(atPath: tmp.path).count) == 1)
    }

    @Test func micOffRecordsWithoutMic() async throws {
        let h = makeHarness()
        await h.model.launch()
        await h.model.setMicEnabled(false)
        await h.model.startTapped()
        #expect(try #require(h.session?.requests.first).micDeviceID == nil)
        #expect(h.model.micToggleEnabled == false)
    }

    @Test func vanishedWindowAtStartShowsPickWindow() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        h.nextStartError.value = CaptureError.sourceNotFound
        await h.model.startTapped()
        #expect(h.model.phase == .ready)
        #expect(h.model.selectedWindow == nil)
        #expect(h.model.windowError == "Chọn cửa sổ cần ghi.")
        let tmp = h.folder.appendingPathComponent(".screenrec-tmp")
        #expect(!FileManager.default.fileExists(atPath: tmp.path))
    }
}
```

- [ ] **Step 4: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter AppModelSetupTests`
Expected: lỗi biên dịch `cannot find 'AppModel' in scope`.

- [ ] **Step 5: Viết AppModel.swift**

`Sources/ScreenRecCore/App/AppModel.swift`:

```swift
import Foundation
import Observation

public enum Phase: Equatable, Sendable {
    case launching, setup, ready, starting, recording, paused, finalizing, saved
}

public struct FinalizeStatus: Equatable, Sendable {
    public var steps: [OutputKind]
    public var index: Int
    public var fraction: Double
    public let duration: Double

    public var overall: Double { steps.isEmpty ? 0 : (Double(index) + fraction) / Double(steps.count) }
    public var currentTitle: String { steps.indices.contains(index) ? steps[index].progressTitle : "" }
}

public struct SavedResult: Equatable, Sendable {
    public let files: [SavedFile]
    public let duration: Double
    public let folder: URL

    public var subtitle: String { Msg.savedSubtitle(duration: duration, count: files.count, folder: folder) }
}

/// State machine của app (spec 6.3) và mọi lựa chọn của người dùng. Giao diện chỉ đọc và gọi hàm ở đây.
@MainActor
@Observable
public final class AppModel {
    let env: AppEnvironment
    var settings: Settings { env.settings }

    public internal(set) var phase: Phase = .launching

    // Lựa chọn, nhớ cho lần sau (FR-15)
    public var sourceKind: SourceKind { didSet { settings.sourceKind = sourceKind; windowError = nil } }
    public var quality: Quality { didSet { settings.quality = quality } }
    public var showsCursor: Bool { didSet { settings.showsCursor = showsCursor } }
    public internal(set) var micEnabled: Bool { didSet { settings.micEnabled = micEnabled } }
    public var exportMp3: Bool { didSet { settings.exportMp3 = exportMp3 } }
    public internal(set) var saveFolder: URL
    public var selectedDisplayID: UInt32? { didSet { settings.displayID = selectedDisplayID } }
    public var selectedMicID: String? { didSet { settings.micDeviceID = selectedMicID } }
    public internal(set) var selectedWindow: WindowItem?

    // Danh sách nguồn
    public internal(set) var displays: [DisplayItem] = []
    public internal(set) var windows: [WindowItem] = []
    public internal(set) var mics: [MicItem] = []

    // Quyền và ổ đĩa
    public internal(set) var screenGranted = false
    public internal(set) var micPermission: MicPermission = .notDetermined
    public internal(set) var freeBytes: Int64?

    // Thông báo trong cửa sổ
    public internal(set) var windowError: String?
    public internal(set) var folderError: String?
    public var notice: String?
    public internal(set) var toast: String?

    // Lần ghi hiện tại
    public internal(set) var sessionHasMic = false
    public internal(set) var micMuted = false
    public internal(set) var micLost = false
    public internal(set) var recordingInfo = ""
    public internal(set) var recordingMicName: String?
    public internal(set) var finalize: FinalizeStatus?
    public internal(set) var saved: SavedResult?

    @ObservationIgnored var clock = RecordingClock()
    @ObservationIgnored var session: RecordingSessionProtocol?
    @ObservationIgnored var pending: PendingRecording?
    @ObservationIgnored var recordingTarget: CaptureTarget?
    @ObservationIgnored var recordingMicID: String?
    @ObservationIgnored var monitorTask: Task<Void, Never>?
    @ObservationIgnored var readyTask: Task<Void, Never>?
    @ObservationIgnored var toastTask: Task<Void, Never>?

    public init(env: AppEnvironment) {
        self.env = env
        let s = env.settings
        sourceKind = s.sourceKind
        quality = s.quality
        showsCursor = s.showsCursor
        micEnabled = s.micEnabled
        exportMp3 = s.exportMp3
        saveFolder = s.saveFolder
        selectedDisplayID = s.displayID
        selectedMicID = s.micDeviceID
    }

    // MARK: Giá trị suy ra cho giao diện

    public var isRecording: Bool { phase == .recording || phase == .paused }
    public var showDisplayPicker: Bool { sourceKind == .display && displays.count >= 2 }
    public var diskLine: String? { freeBytes.map { DiskMath.freeLine(freeBytes: $0, quality: quality) } }
    public var diskWarning: Bool { freeBytes.map { DiskMath.needsConfirm(freeBytes: $0) } ?? false }

    /// Badge 14: lúc Sẵn sàng bật/tắt việc ghi mic, khi đang ghi thì tắt/bật tiếng mic (BR-03, BR-08).
    public var micToggleEnabled: Bool {
        switch phase {
        case .ready: return micPermission != .denied
        case .recording, .paused: return sessionHasMic && !micLost
        default: return false
        }
    }

    public var micSwitchOn: Bool {
        switch phase {
        case .recording, .paused: return sessionHasMic && !micMuted && !micLost
        default: return micEnabled && micPermission != .denied
        }
    }

    public var micStatusTitle: String { micSwitchOn ? Msg.micRecording : Msg.micMuted }

    public func elapsed(at date: Date) -> TimeInterval { clock.elapsed(at: date) }

    // MARK: Khởi động và cài đặt lần đầu

    public func launch() async {
        refreshPermissions()
        guard settings.isSetUp else {
            phase = .setup
            return
        }
        phase = .ready
        await refreshSources()
        refreshDisk()
        startReadyTimer()
    }

    public func refreshPermissions() {
        screenGranted = env.permissions.screenGranted
        micPermission = env.permissions.micPermission
        if micPermission == .denied && !isRecording { micEnabled = false }
    }

    /// Badge 5: lần đầu hiện hộp xin quyền của macOS, các lần sau mở thẳng System Settings.
    public func requestScreenPermission() {
        if settings.screenPermissionRequested {
            env.permissions.openScreenSettings()
        } else {
            settings.screenPermissionRequested = true
            _ = env.permissions.requestScreen()
        }
        refreshPermissions()
    }

    public func requestMicPermission() async {
        switch env.permissions.micPermission {
        case .notDetermined: _ = await env.permissions.requestMic()
        case .denied: env.permissions.openMicSettings()
        case .granted: break
        }
        refreshPermissions()
    }

    public func openMicSettings() { env.permissions.openMicSettings() }

    @discardableResult
    public func chooseFolder(_ url: URL) -> Bool {
        guard env.folderCheck(url) else {
            folderError = Msg.folderNotWritable
            return false
        }
        folderError = nil
        saveFolder = url
        settings.saveFolder = url
        refreshDisk()
        return true
    }

    public func finishSetup() {
        guard chooseFolder(saveFolder) else { return }
        settings.isSetUp = true
        phase = .ready
        startReadyTimer()
        Task { await refreshSources() }
    }

    // MARK: Nguồn ghi và micro

    public func refreshSources() async {
        displays = (try? await env.sources.displays()) ?? []
        if let d = DisplaySelection.resolve(selected: selectedDisplayID, available: displays) { selectedDisplayID = d.id }
        refreshMics()
    }

    public func refreshMics() {
        mics = env.mics.microphones()
        if !isRecording, !mics.isEmpty { selectedMicID = MicSelection.resolve(selected: selectedMicID, available: mics)?.id }
    }

    /// Badge 11: danh sách làm mới mỗi lần mở.
    public func refreshWindows() async {
        windows = (try? await env.sources.windows()) ?? []
        if let w = selectedWindow, !windows.contains(where: { $0.id == w.id }) { selectedWindow = nil }
    }

    public func selectWindow(_ window: WindowItem) {
        selectedWindow = window
        windowError = nil
    }

    public func setMicEnabled(_ on: Bool) async {
        guard phase == .ready else { return }
        guard on else {
            micEnabled = false
            return
        }
        switch env.permissions.micPermission {
        case .granted: micEnabled = true
        case .notDetermined: micEnabled = await env.permissions.requestMic()
        case .denied: micEnabled = false
        }
        refreshPermissions()
    }

    // MARK: Ổ đĩa

    public func refreshDisk() { freeBytes = env.disk.freeBytes(at: saveFolder) }

    /// Badge 19 cập nhật mỗi phút lúc Sẵn sàng.
    func startReadyTimer() {
        readyTask?.cancel()
        readyTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                if self.phase == .ready { self.refreshDisk() }
            }
        }
    }

    // MARK: Bắt đầu ghi (BR-04)

    public func startTapped() async {
        guard phase == .ready else { return }
        windowError = nil
        folderError = nil
        notice = nil
        refreshPermissions()
        // (1) quyền ghi màn hình
        guard screenGranted else {
            if await env.dialogs.ask(.noScreenPermission) == .primary { env.permissions.openScreenSettings() }
            return
        }
        // (2) đã chọn cửa sổ
        if sourceKind == .window && selectedWindow == nil {
            windowError = Msg.pickWindow
            return
        }
        // (3) thư mục lưu ghi được
        guard env.folderCheck(saveFolder) else {
            folderError = Msg.folderNotWritable
            return
        }
        // (4) dung lượng trống
        refreshDisk()
        if let free = freeBytes, DiskMath.needsConfirm(freeBytes: free) {
            guard await env.dialogs.ask(.lowDisk(freeBytes: free)) == .secondary else { return }
        }
        await beginRecording()
    }

    func beginRecording() async {
        phase = .starting
        if sourceKind == .display && displays.isEmpty { await refreshSources() }
        let target: CaptureTarget
        let sourceName: String
        switch sourceKind {
        case .display:
            guard let d = DisplaySelection.resolve(selected: selectedDisplayID, available: displays) else {
                notice = Msg.startFailed
                phase = .ready
                return
            }
            target = .display(d.id)
            sourceName = d.name
        case .window:
            guard let w = selectedWindow else {
                windowError = Msg.pickWindow
                phase = .ready
                return
            }
            target = .window(w.id)
            sourceName = w.label
        }
        let mic = (micEnabled && micPermission == .granted) ? MicSelection.resolve(selected: selectedMicID, available: mics) : nil
        let started = env.now()
        let info = SessionInfo(startedAt: started, sourceName: sourceName, quality: quality, hasMic: mic != nil,
                               exportMp3: exportMp3, baseName: OutputPlan.baseName(startedAt: started))
        let store = RecoveryStore(saveFolder: saveFolder)
        var created: PendingRecording?
        do {
            let p = try store.create(info)
            created = p
            let s = env.makeSession(p.movieURL)
            try await s.start(CaptureRequest(target: target, quality: quality, showsCursor: showsCursor, micDeviceID: mic?.id))
            session = s
            pending = p
            recordingTarget = target
            sessionHasMic = mic != nil
            recordingMicID = mic?.id
            recordingMicName = mic?.name
            micMuted = false
            micLost = false
            recordingInfo = Msg.recordingInfo(source: sourceName, quality: quality, mp3: exportMp3)
            clock.start(at: env.now())
            phase = .recording
        } catch {
            if let created { try? store.remove(created) }
            if target.isWindow, (error as? CaptureError) == .sourceNotFound {
                selectedWindow = nil
                windowError = Msg.pickWindow
            } else {
                notice = Msg.startFailed
            }
            phase = .ready
        }
    }
}
```

- [ ] **Step 6: Chạy test, thấy qua**

Run: `scripts/test.sh --filter AppModelSetupTests`
Expected: PASS hết.

- [ ] **Step 7: Commit**

```bash
git add Sources/ScreenRecCore/App Tests/ScreenRecCoreTests/Support/Fakes.swift Tests/ScreenRecCoreTests/AppModelSetupTests.swift
git commit -m "feat: add AppModel setup flow and BR-04 start checks" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 18: AppModel phần 2: tạm dừng, dừng, tạo file, sự cố, khôi phục, thoát

**Files:**
- Create: `Sources/ScreenRecCore/App/AppModel+Session.swift`, `Tests/ScreenRecCoreTests/AppModelSessionTests.swift`
- Modify: `Sources/ScreenRecCore/App/AppModel.swift` (hàm `launch()` và `beginRecording()`)

**Interfaces:**
- Consumes: `AppModel` (Task 17), `Finalizing`, `RecoveryStore`, `OutputPlan`.
- Produces (trên `AppModel`): `togglePause()`, `toggleMicMute()`, `stopAndFinalize() async`, `newRecording()`, `open(_ file: SavedFile)`, `openSaveFolder()`, `revealSaved()`, `checkIncidents() async`, `screensChanged() async`, `micsChanged()`, `checkRecovery() async`, `confirmQuit() async -> Bool`.

- [ ] **Step 1: Viết test thất bại**

`Tests/ScreenRecCoreTests/AppModelSessionTests.swift`:

```swift
import Foundation
import Testing
@testable import ScreenRecCore

@MainActor
@Suite struct AppModelSessionTests {
    func recording(_ h: Harness) async {
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
    }

    var tmpPath: (Harness) -> String { { $0.folder.appendingPathComponent(".screenrec-tmp").path } }

    @Test func pauseFreezesClockAndPausesSession() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.model.togglePause()
        #expect(h.model.phase == .paused)
        h.advance(10)
        #expect(h.model.elapsed(at: h.now.value) == 5)
        h.model.togglePause()
        #expect(h.model.phase == .recording)
        #expect(h.session?.calls == ["pause", "resume"])
    }

    @Test func micMuteOnlyWhenRecordingMic() async {
        let h = makeHarness()
        await recording(h)
        h.model.toggleMicMute()
        #expect(h.model.micMuted)
        #expect(h.model.micStatusTitle == "Mic: đã tắt tiếng")
        #expect(h.session?.calls == ["mute:true"])

        let h2 = makeHarness()
        await h2.model.launch()
        await h2.model.setMicEnabled(false)
        await h2.model.startTapped()
        h2.model.toggleMicMute()
        #expect(h2.session?.calls == [])
    }

    @Test func tooShortRecordingIsDiscarded() async {
        let h = makeHarness()
        await recording(h)
        h.advance(0.5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu.")
        #expect(h.finalizer.plans.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func stopCreatesFilesAndShowsSaved() async throws {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.session?.calls.last == "stop")
        #expect(h.model.phase == .saved)
        let plan = try #require(h.finalizer.plans.first)
        #expect(plan.map(\.kind) == [.mp4, .mp3Mix, .mp3System, .mp3Mic])
        #expect(plan[0].url.lastPathComponent == "\(OutputPlan.baseName(startedAt: Date(timeIntervalSince1970: 1_797_431_405))).mp4")
        #expect(h.finalizer.lenients == [false])
        let saved = try #require(h.model.saved)
        #expect(saved.subtitle == "Dài 00:00:05 · 4 file trong \(Format.displayPath(h.folder))")
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
        h.model.revealSaved()
        #expect(h.opened.value == [plan[0].url])
        h.model.newRecording()
        #expect(h.model.phase == .ready)
    }

    @Test func finalizeFailureKeepsIntermediate() async {
        let h = makeHarness()
        await recording(h)
        h.finalizer.error = FinalizeError(underlying: MediaError.noVideo)
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Không tạo được file mp4. Bản ghi gốc vẫn được giữ, mở lại ScreenRec để thử lại.")
        #expect(FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func closedWindowStopsAndSaves() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        await h.model.startTapped()
        h.advance(5)
        h.sources.existingWindows = []
        await h.model.checkIncidents()
        #expect(h.model.toast == "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func streamStopOnDisplayShowsDisplayMessage() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.session?.onStop?(.sourceGone)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.model.toast == "Màn hình đang ghi đã bị ngắt nên ScreenRec đã dừng và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func lowDiskWhileRecordingStops() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.disk.bytes = 400_000_000
        await h.model.checkIncidents()
        #expect(h.model.toast == "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func lostMicKeepsRecordingSilently() async {
        let h = makeHarness()
        await recording(h)
        h.mics.items = []
        h.model.micsChanged()
        #expect(h.model.phase == .recording)
        #expect(h.model.micLost)
        #expect(h.model.micToggleEnabled == false)
        #expect(h.session?.calls == ["mute:true"])
        #expect(h.model.toast == "Micro vừa bị ngắt. Video vẫn đang ghi, tiếng mic từ lúc này sẽ im lặng.")
    }

    func leaveUnfinished(_ h: Harness, exportMp3: Bool) throws {
        let info = SessionInfo(startedAt: Date(timeIntervalSince1970: 1_797_412_320), sourceName: "Màn hình tích hợp",
                               quality: .standard, hasMic: true, exportMp3: true, baseName: "ScreenRec 2026-12-16 09-12-00")
        let p = try RecoveryStore(saveFolder: h.folder).create(info)
        try Data([1]).write(to: p.movieURL)
        h.model.exportMp3 = exportMp3
    }

    @Test func recoveryRestoresWithCurrentMp3Choice() async throws {
        let h = makeHarness(dialogAnswers: [.primary])
        try leaveUnfinished(h, exportMp3: false)
        await h.model.launch()
        let date = Format.recoveryDate(Date(timeIntervalSince1970: 1_797_412_320))
        #expect(h.dialogs.asked == [.recovery(date: date, duration: "00:02:05")])
        #expect(h.finalizer.lenients == [true])
        #expect(h.finalizer.plans.first?.map(\.kind) == [.mp4])
        #expect(h.model.phase == .saved)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func recoveryDeleteAsksTwice() async throws {
        let h = makeHarness(dialogAnswers: [.secondary, .secondary])
        try leaveUnfinished(h, exportMp3: true)
        await h.model.launch()
        #expect(h.dialogs.asked.count == 2)
        #expect(h.dialogs.asked.last == .confirmDeleteRecovery)
        #expect(h.finalizer.plans.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func recoveryDeleteCancelledKeepsFiles() async throws {
        let h = makeHarness(dialogAnswers: [.secondary, .primary])
        try leaveUnfinished(h, exportMp3: true)
        await h.model.launch()
        #expect(FileManager.default.fileExists(atPath: tmpPath(h)))
        #expect(h.model.phase == .ready)
    }

    @Test func quitWhileRecording() async {
        let h = makeHarness(dialogAnswers: [.primary, .secondary])
        await recording(h)
        h.advance(5)
        #expect(await h.model.confirmQuit() == false)
        #expect(h.model.phase == .recording)
        #expect(await h.model.confirmQuit() == true)
        #expect(h.model.phase == .saved)
        #expect(h.dialogs.asked == [.quitWhileRecording, .quitWhileRecording])
    }

    @Test func quitWhenIdleNeedsNoDialog() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(await h.model.confirmQuit())
        #expect(h.dialogs.asked.isEmpty)
    }
}
```

- [ ] **Step 2: Chạy test, thấy lỗi**

Run: `scripts/test.sh --filter AppModelSessionTests`
Expected: lỗi biên dịch, `AppModel` chưa có `togglePause`, `stopAndFinalize`, `checkIncidents`...

- [ ] **Step 3: Viết AppModel+Session.swift**

`Sources/ScreenRecCore/App/AppModel+Session.swift`:

```swift
import Foundation

extension AppModel {
    // MARK: Khi đang ghi (FR-09)

    public func togglePause() {
        guard let session else { return }
        switch phase {
        case .recording:
            session.pause()
            clock.pause(at: env.now())
            phase = .paused
        case .paused:
            session.resume()
            clock.resume(at: env.now())
            phase = .recording
        default:
            break
        }
    }

    /// BR-08: chỉ tắt/bật tiếng được khi lúc bắt đầu đã bật mic.
    public func toggleMicMute() {
        guard isRecording, sessionHasMic, !micLost, let session else { return }
        micMuted.toggle()
        session.setMicMuted(micMuted)
    }

    // MARK: Dừng và tạo file (FR-10)

    public func stopAndFinalize() async {
        guard isRecording, let session, let pending else { return }
        let duration = clock.elapsed(at: env.now())
        stopMonitors()
        self.session = nil
        self.pending = nil
        recordingTarget = nil
        phase = .finalizing
        finalize = FinalizeStatus(steps: [], index: 0, fraction: 0, duration: duration)
        do {
            try await session.stop()
        } catch {
            finalize = nil
            notice = Msg.finalizeFailed
            phase = .ready
            return
        }
        // BR-12
        if duration < 1 {
            try? RecoveryStore(saveFolder: saveFolder).remove(pending)
            finalize = nil
            notice = Msg.tooShort
            phase = .ready
            refreshDisk()
            return
        }
        await runFinalize(pending, duration: duration, lenient: false)
    }

    func runFinalize(_ p: PendingRecording, duration: Double, lenient: Bool) async {
        let plan = OutputPlan.make(baseName: p.info.baseName, folder: saveFolder, exportMp3: exportMp3, hasMic: p.info.hasMic)
        phase = .finalizing
        finalize = FinalizeStatus(steps: plan.map(\.kind), index: 0, fraction: 0, duration: duration)
        do {
            let files = try await env.finalizer.run(input: p.movieURL, plan: plan, lenient: lenient) { [weak self] index, fraction in
                Task { @MainActor in
                    self?.finalize?.index = index
                    self?.finalize?.fraction = fraction
                }
            }
            try? RecoveryStore(saveFolder: saveFolder).remove(p)
            finalize = nil
            saved = SavedResult(files: files, duration: duration, folder: saveFolder)
            phase = .saved
        } catch {
            // BR-16: giữ thư mục tạm để thử lại bằng khôi phục.
            finalize = nil
            notice = Msg.finalizeFailed
            phase = .ready
        }
        refreshDisk()
    }

    public func newRecording() {
        saved = nil
        notice = nil
        phase = .ready
        refreshDisk()
    }

    public func open(_ file: SavedFile) { env.openURL(file.url) }
    public func openSaveFolder() { env.openURL(saveFolder) }

    public func revealSaved() {
        if let mp4 = saved?.files.first(where: { $0.kind == .mp4 }) { env.reveal([mp4.url]) }
    }

    // MARK: Sự cố khi đang ghi (BR-13)

    func handleCaptureStop(_ reason: CaptureStopReason) async {
        guard isRecording else { return }
        showToast(recordingTarget?.isWindow == true ? Msg.windowClosed : Msg.displayGone)
        await stopAndFinalize()
    }

    public func checkIncidents() async {
        await checkDisk()
        await checkWindow()
    }

    func checkDisk() async {
        guard isRecording else { return }
        if let free = env.disk.freeBytes(at: saveFolder), DiskMath.mustStop(freeBytes: free) {
            showToast(Msg.diskFull)
            await stopAndFinalize()
        }
    }

    func checkWindow() async {
        guard isRecording, case let .window(id)? = recordingTarget else { return }
        if await !env.sources.windowExists(id) {
            showToast(Msg.windowClosed)
            await stopAndFinalize()
        }
    }

    /// Gọi khi cắm/rút màn hình. Màn hình đang ghi biến mất thì dừng và lưu.
    public func screensChanged() async {
        await refreshSources()
        if isRecording, case let .display(id)? = recordingTarget, !displays.contains(where: { $0.id == id }) {
            showToast(Msg.displayGone)
            await stopAndFinalize()
        }
    }

    /// Gọi khi cắm/rút micro. Micro đang ghi biến mất thì ghi tiếp với tiếng mic im lặng.
    public func micsChanged() {
        refreshMics()
        guard isRecording, sessionHasMic, !micLost, let id = recordingMicID, !mics.contains(where: { $0.id == id }) else { return }
        micLost = true
        micMuted = true
        session?.setMicMuted(true)
        showToast(Msg.micLost)
    }

    func startMonitors() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                tick += 2
                guard let self, self.isRecording else { return }
                if tick % 10 == 0 { await self.checkDisk() }
                await self.checkWindow()
            }
        }
    }

    func stopMonitors() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    /// Badge 34: hiện 6 giây rồi tự ẩn.
    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, self.toast == text else { return }
            self.toast = nil
        }
    }

    // MARK: Khôi phục (BR-14) và thoát (BR-15)

    public func checkRecovery() async {
        guard phase == .ready else { return }
        let store = RecoveryStore(saveFolder: saveFolder)
        guard let p = store.scanUnfinished().first else { return }
        let duration = await env.probeDuration(p.movieURL) ?? 0
        let kind = DialogKind.recovery(date: Format.recoveryDate(p.info.startedAt), duration: Format.hms(duration))
        if await env.dialogs.ask(kind) == .primary {
            await runFinalize(p, duration: duration, lenient: true)
        } else if await env.dialogs.ask(.confirmDeleteRecovery) == .secondary {
            try? store.remove(p)
        }
    }

    /// Trả true nếu được phép thoát. Đang ghi thì hỏi lại; chọn Dừng và thoát thì lưu xong mới trả true.
    public func confirmQuit() async -> Bool {
        switch phase {
        case .recording, .paused:
            guard await env.dialogs.ask(.quitWhileRecording) == .secondary else { return false }
            await stopAndFinalize()
            return true
        case .finalizing:
            return false
        default:
            return true
        }
    }
}
```

- [ ] **Step 4: Nối launch() và beginRecording() với phần mới**

Trong `Sources/ScreenRecCore/App/AppModel.swift`, thay thân `launch()` bằng:

```swift
    public func launch() async {
        refreshPermissions()
        env.mics.onChange = { [weak self] in self?.micsChanged() }
        guard settings.isSetUp else {
            phase = .setup
            return
        }
        phase = .ready
        await refreshSources()
        refreshDisk()
        startReadyTimer()
        await checkRecovery()
    }
```

Trong `beginRecording()`, ngay sau dòng `let s = env.makeSession(p.movieURL)` thêm:

```swift
            s.onStop = { [weak self] reason in
                Task { @MainActor in await self?.handleCaptureStop(reason) }
            }
```

và ngay sau dòng `phase = .recording` thêm:

```swift
            startMonitors()
```

- [ ] **Step 5: Chạy test, thấy qua**

Run: `scripts/test.sh --filter "AppModelSessionTests|AppModelSetupTests"`
Expected: PASS hết.

- [ ] **Step 6: Chạy toàn bộ test**

Run: `scripts/test.sh`
Expected: mọi test PASS.

- [ ] **Step 7: Commit**

```bash
git add Sources/ScreenRecCore/App Tests/ScreenRecCoreTests/AppModelSessionTests.swift
git commit -m "feat: handle pause, stop, incidents, recovery and quit in AppModel" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---
### Task 19: Đóng gói .app, biểu tượng, dmg

Làm trước giao diện để các task giao diện kiểm tra bằng app thật (quyền micro cần `NSMicrophoneUsageDescription` trong Info.plist, `swift run` không có).

**Files:**
- Create: `Resources/Info.plist`, `scripts/make-icon.swift`, `Resources/AppIcon.icns` (do script tạo), `scripts/build-app.sh`, `scripts/make-dmg.sh`

**Interfaces:**
- Produces: `scripts/build-app.sh [--debug]` tạo `build/ScreenRec.app` (universal ở chế độ release, chỉ kiến trúc máy ở `--debug`), ký ad-hoc; `scripts/make-dmg.sh` tạo `build/ScreenRec.dmg` và `build/ScreenRec.zip`. Biến môi trường `VERSION` ghi đè phiên bản (mặc định lấy tag git, không có tag thì `0.1.0`).

- [ ] **Step 1: Viết Info.plist**

`Resources/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>vi</string>
    <key>CFBundleDisplayName</key><string>ScreenRec</string>
    <key>CFBundleExecutable</key><string>ScreenRec</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>io.github.sonvh33.screenrec</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>ScreenRec</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>__VERSION__</string>
    <key>CFBundleVersion</key><string>__VERSION__</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.video</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSMicrophoneUsageDescription</key><string>ScreenRec dùng micro để ghi tiếng của bạn khi bật Ghi tiếng mic.</string>
</dict>
</plist>
```

Run: `plutil -lint Resources/Info.plist`
Expected: `Resources/Info.plist: OK`.

- [ ] **Step 2: Viết script vẽ biểu tượng và tạo .icns**

`scripts/make-icon.swift`:

```swift
// Vẽ biểu tượng ScreenRec ra một .iconset. Chạy: swift scripts/make-icon.swift Resources/AppIcon.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let specs: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func draw(_ size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = body.width * 0.225
    let gradient = NSGradient(starting: NSColor(srgbRed: 0.18, green: 0.20, blue: 0.25, alpha: 1),
                              ending: NSColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 1))!
    gradient.draw(in: NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius), angle: -90)
    let screen = body.insetBy(dx: body.width * 0.17, dy: body.height * 0.26).offsetBy(dx: 0, dy: body.height * 0.04)
    NSColor(white: 1, alpha: 0.14).setFill()
    NSBezierPath(roundedRect: screen, xRadius: s * 0.03, yRadius: s * 0.03).fill()
    let d = body.width * 0.26
    NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: body.midX - d / 2, y: screen.midY - d / 2, width: d, height: d)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, size) in specs {
    try draw(size).write(to: out.appendingPathComponent("\(name).png"))
}
print("Đã vẽ \(specs.count) ảnh vào \(out.path)")
```

Run:

```bash
swift scripts/make-icon.swift build/AppIcon.iconset
mkdir -p Resources && iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
```

Expected: `Resources/AppIcon.icns` tồn tại. Mở bằng Quick Look (`qlmanage -p Resources/AppIcon.icns`) thấy ô vuông bo góc tối, màn hình mờ và chấm đỏ ở giữa.

- [ ] **Step 3: Viết build-app.sh**

`scripts/build-app.sh`:

```bash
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
```

Run: `chmod +x scripts/build-app.sh && scripts/build-app.sh`
Expected: dòng cuối `Đã dựng build/ScreenRec.app 0.1.0 (x86_64 arm64)`.

- [ ] **Step 4: Kiểm tra chữ ký, kích thước (NFR-01, NFR-08)**

Run:

```bash
codesign -dv build/ScreenRec.app 2>&1 | grep -E "Signature|Identifier"
du -sh build/ScreenRec.app
```

Expected: `Signature=adhoc`, `Identifier=io.github.sonvh33.screenrec`, kích thước dưới 15 MB.

- [ ] **Step 5: Viết make-dmg.sh**

`scripts/make-dmg.sh`:

```bash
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
```

Run: `chmod +x scripts/make-dmg.sh && scripts/make-dmg.sh`
Expected: in ra kích thước của `ScreenRec.dmg` và `ScreenRec.zip`. Mở dmg (`open build/ScreenRec.dmg`) thấy ScreenRec và lối tắt Applications, rồi đẩy ra (`hdiutil detach /Volumes/ScreenRec`).

- [ ] **Step 6: Commit**

```bash
git add Resources scripts/make-icon.swift scripts/build-app.sh scripts/make-dmg.sh
git commit -m "build: assemble universal ad-hoc signed app, dmg and zip" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 20: Khung app AppKit, hộp thoại, màn Cài đặt lần đầu

**Files:**
- Delete: `Sources/ScreenRec/main.swift`
- Create: `Sources/ScreenRec/ScreenRecApp.swift`, `Sources/ScreenRec/AlertPresenter.swift`, `Sources/ScreenRec/Views/RootView.swift`, `Sources/ScreenRec/Views/Components.swift`, `Sources/ScreenRec/Views/SetupView.swift`

**Interfaces:**
- Consumes: `AppModel`, `AppEnvironment.live`, `DialogPresenting`, `DialogKind`, `Msg`, `Format`.
- Produces: `GroupedSection(title:footer:content:)`, `ErrorLine(_:)`, `PathLink(url:action:)`, `FolderPicker.pick(startingAt:)`, `Color.srRed`, `Color.srWarning`, `Color.srStopButton`; `RootView(model:)` chuyển màn theo `model.phase`. Task 21, 22 dùng các thành phần này.
- Lý do dùng AppKit cho khung app: cần chặn đóng cửa sổ và Cmd+Q khi đang ghi (BR-15). Cửa sổ là `NSWindow` chứa `NSHostingController`, AppDelegate làm delegate cho cả app và cửa sổ.

- [ ] **Step 1: Viết AlertPresenter.swift**

`Sources/ScreenRec/AlertPresenter.swift`:

```swift
import AppKit
import ScreenRecCore

/// Hiện hộp thoại 30 đến 33 bằng NSAlert dạng sheet. Nút thêm vào đầu tiên là nút mặc định (phím Return).
@MainActor
final class AlertPresenter: DialogPresenting {
    weak var window: NSWindow?

    func ask(_ kind: DialogKind) async -> DialogChoice {
        let alert = NSAlert()
        alert.messageText = kind.title
        alert.informativeText = kind.message
        alert.alertStyle = .warning
        alert.addButton(withTitle: kind.primaryButton)
        let secondary = alert.addButton(withTitle: kind.secondaryButton)
        secondary.hasDestructiveAction = kind.secondaryIsDestructive
        guard let window, window.isVisible else {
            return alert.runModal() == .alertFirstButtonReturn ? .primary : .secondary
        }
        return await withCheckedContinuation { cont in
            alert.beginSheetModal(for: window) { response in
                cont.resume(returning: response == .alertFirstButtonReturn ? .primary : .secondary)
            }
        }
    }
}
```

- [ ] **Step 2: Viết ScreenRecApp.swift**

Xóa `Sources/ScreenRec/main.swift` (`git rm Sources/ScreenRec/main.swift`), rồi tạo `Sources/ScreenRec/ScreenRecApp.swift`:

```swift
import AppKit
import ScreenRecCore
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var model: AppModel!
    private let alerts = AlertPresenter()
    private var observers: [NSObjectProtocol] = []

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel(env: .live(dialogs: alerts))
        let hosting = NSHostingController(rootView: RootView(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        window = NSWindow(contentViewController: hosting)
        window.title = "ScreenRec"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("ScreenRecMain")
        alerts.window = window
        buildMenu()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.refreshPermissions() }
        })
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let model = self?.model else { return }
                Task { await model.screensChanged() }
            }
        })
        Task { await model.launch() }
    }

    // BR-15: Cmd+Q khi đang ghi thì hỏi lại, lưu xong mới thoát.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        switch model.phase {
        case .recording, .paused:
            Task {
                let ok = await model.confirmQuit()
                NSApp.reply(toApplicationShouldTerminate: ok)
            }
            return .terminateLater
        case .finalizing:
            return .terminateCancel
        default:
            return .terminateNow
        }
    }

    // Đóng cửa sổ là thoát app. Đang ghi thì hỏi lại như Cmd+Q.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        switch model.phase {
        case .recording, .paused:
            Task { if await model.confirmQuit() { NSApp.terminate(nil) } }
        case .finalizing:
            break
        default:
            NSApp.terminate(nil)
        }
        return false
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Giới thiệu ScreenRec", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Ẩn ScreenRec", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Thoát ScreenRec", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Sửa")
        editMenu.addItem(withTitle: "Cắt", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Sao chép", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Dán", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Chọn tất cả", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Cửa sổ")
        windowMenu.addItem(withTitle: "Thu nhỏ", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }
}
```

- [ ] **Step 3: Viết Components.swift**

`Sources/ScreenRec/Views/Components.swift`:

```swift
import AppKit
import ScreenRecCore
import SwiftUI

extension Color {
    /// Màu đã đo tương phản ở prototype (từ 4,5:1 trên nền sáng và tối).
    static let srRed = adaptive(light: NSColor(srgbRed: 0xD1 / 255, green: 0x2F / 255, blue: 0x33 / 255, alpha: 1),
                                dark: NSColor(srgbRed: 1, green: 0x5A / 255, blue: 0x52 / 255, alpha: 1))
    static let srWarning = adaptive(light: NSColor(srgbRed: 0x9A / 255, green: 0x5A / 255, blue: 0, alpha: 1),
                                    dark: .systemOrange)
    static let srStopButton = adaptive(light: NSColor(srgbRed: 0xD1 / 255, green: 0x2F / 255, blue: 0x33 / 255, alpha: 1),
                                       dark: NSColor(srgbRed: 0xC4 / 255, green: 0x34 / 255, blue: 0x2F / 255, alpha: 1))

    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
}

/// Nhóm có tiêu đề như form của System Settings.
struct GroupedSection<Content: View>: View {
    let title: String?
    var footer: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
            if let footer {
                Text(footer).font(.caption).foregroundStyle(.secondary).padding(.leading, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ErrorLine: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(.caption)
            .foregroundStyle(Color.srRed)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Đường dẫn rút gọn ~, cắt giữa, rê chuột hiện đầy đủ.
struct PathLink: View {
    let url: URL
    var action: (() -> Void)? = nil

    var body: some View {
        let text = Text(Format.displayPath(url)).lineLimit(1).truncationMode(.middle)
        Group {
            if let action {
                Button(action: action) { text }.buttonStyle(.link)
            } else {
                text
            }
        }
        .help(url.path)
    }
}

@MainActor
enum FolderPicker {
    static func pick(startingAt url: URL) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Chọn"
        panel.directoryURL = url
        return panel.runModal() == .OK ? panel.url : nil
    }
}
```

- [ ] **Step 4: Viết RootView.swift**

`Sources/ScreenRec/Views/RootView.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .launching:
                ProgressView().frame(height: 200)
            case .setup:
                SetupView(model: model)
            case .ready, .starting:
                MainFormView(model: model)
            case .recording, .paused:
                RecordingView(model: model)
            case .finalizing:
                ProcessingView(model: model)
            case .saved:
                SavedView(model: model)
            }
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { ToastView(text: model.toast) }
        .animation(.default, value: model.toast)
    }
}
```

`MainFormView`, `RecordingView`, `ProcessingView`, `SavedView`, `ToastView` có ở Task 21 và 22. Để task này build được, tạo tạm năm view đó trong `Sources/ScreenRec/Views/Placeholders.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct MainFormView: View { let model: AppModel; var body: some View { Text("Sẵn sàng").padding(40) } }
struct RecordingView: View { let model: AppModel; var body: some View { Text("Đang ghi").padding(40) } }
struct ProcessingView: View { let model: AppModel; var body: some View { Text("Đang tạo file…").padding(40) } }
struct SavedView: View { let model: AppModel; var body: some View { Text("Đã lưu bản ghi").padding(40) } }
struct ToastView: View { let text: String?; var body: some View { EmptyView() } }
```

File này bị xóa dần ở Task 21 và 22.

- [ ] **Step 5: Viết SetupView.swift (badge 1 đến 8)**

`Sources/ScreenRec/Views/SetupView.swift`:

```swift
import AppKit
import ScreenRecCore
import SwiftUI

struct SetupView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 18) {
            // Badge 1
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
                Text("Chào mừng đến ScreenRec").font(.title2.weight(.semibold))
                Text("Thiết lập một lần, lần sau mở là ghi được ngay.").foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            // Badge 2, 3
            GroupedSection(title: "Thư mục tự động lưu bản ghi",
                           footer: "Mỗi lần bấm Dừng, file tự lưu vào đây. Đổi được sau trong màn chính.") {
                HStack {
                    Image(systemName: "folder").foregroundStyle(.secondary).accessibilityHidden(true)
                    PathLink(url: model.saveFolder)
                    Spacer()
                    Button("Chọn thư mục…") { pickFolder() }
                }
                if let error = model.folderError { ErrorLine(error) }
            }

            // Badge 4 đến 7
            GroupedSection(title: "Quyền cần cấp") {
                PermissionRow(title: "Ghi màn hình và âm thanh hệ thống", granted: model.screenGranted,
                              pending: "Chưa cấp · bắt buộc", required: true) {
                    model.requestScreenPermission()
                }
                Divider()
                PermissionRow(title: "Micro", granted: model.micPermission == .granted,
                              pending: "Chưa cấp · cần khi ghi tiếng mic", required: false) {
                    Task { await model.requestMicPermission() }
                }
            }

            // Badge 8
            Button { model.finishSetup() } label: {
                Text("Bắt đầu dùng").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(20)
    }

    private func pickFolder() {
        if let url = FolderPicker.pick(startingAt: model.saveFolder) { model.chooseFolder(url) }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let pending: String
    let required: Bool
    let request: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(granted ? "Đã cấp" : pending)
                    .font(.caption)
                    .foregroundStyle(granted ? Color.green : (required ? Color.srWarning : Color.secondary))
            }
            Spacer()
            if !granted { Button("Cấp quyền", action: request) }
        }
        .accessibilityElement(children: .combine)
    }
}
```

- [ ] **Step 6: Build app và xem màn Cài đặt**

Run:

```bash
swift build
defaults delete io.github.sonvh33.screenrec 2>/dev/null; scripts/build-app.sh --debug && open build/ScreenRec.app
```

Expected: `swift build` không lỗi. App mở cửa sổ rộng 420 có màn Cài đặt lần đầu đúng thứ tự badge 1 đến 8 của prototype (tiêu đề chào mừng, thư mục `~/Movies/ScreenRec`, hai dòng quyền, nút Bắt đầu dùng). Chụp màn hình bằng `screencapture -x build/setup.png` rồi so với prototype ở trạng thái "Cài đặt lần đầu". Bấm Cấp quyền ghi màn hình thấy hộp xin quyền của macOS. Bấm Bắt đầu dùng chuyển sang chữ "Sẵn sàng" (view tạm). Thoát app bằng Cmd+Q.

- [ ] **Step 7: Commit**

```bash
git add -A Sources/ScreenRec
git commit -m "feat: add AppKit shell, alert presenter and first-run setup screen" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 21: Màn chính trạng thái Sẵn sàng và ô chọn cửa sổ

**Files:**
- Create: `Sources/ScreenRec/Views/MainFormView.swift`, `Sources/ScreenRec/Views/WindowPicker.swift`
- Modify: `Sources/ScreenRec/Views/Placeholders.swift` (xóa dòng `MainFormView`)

**Interfaces:**
- Consumes: `AppModel` (thuộc tính và hàm ở Task 17, 18), `GroupedSection`, `ErrorLine`, `PathLink`, `FolderPicker`, màu `sr*` (Task 20), `WindowFilter` (Task 15), `Quality`, `SourceKind`, `Msg`.

- [ ] **Step 1: Viết WindowPicker.swift (badge 11)**

`Sources/ScreenRec/Views/WindowPicker.swift`:

```swift
import AppKit
import ScreenRecCore
import SwiftUI

struct WindowPicker: View {
    @Bindable var model: AppModel
    @State private var open = false
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                query = ""
                open = true
                Task { await model.refreshWindows() }
            } label: {
                HStack {
                    Text(model.selectedWindow?.label ?? "Gõ tên app hoặc tiêu đề cửa sổ")
                        .foregroundStyle(model.selectedWindow == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(model.windowError == nil ? Color(nsColor: .separatorColor) : Color.srRed,
                                  lineWidth: model.windowError == nil ? 1 : 2))
            }
            .buttonStyle(.plain)
            .help(model.selectedWindow?.label ?? "")
            .accessibilityLabel("Cửa sổ")
            .accessibilityValue(model.selectedWindow?.label ?? "Chưa chọn")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(spacing: 0) {
                    TextField("Lọc cửa sổ…", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .padding(8)
                    List(filtered) { item in
                        Button {
                            model.selectWindow(item)
                            open = false
                        } label: {
                            HStack(spacing: 8) {
                                AppIcon(bundleID: item.bundleID)
                                Text(item.label).lineLimit(1).truncationMode(.tail)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 360, height: 260)
                }
            }
            if let error = model.windowError { ErrorLine(error) }
        }
    }

    private var filtered: [WindowItem] { model.windows.filter { WindowFilter.matches($0, query: query) } }
}

private struct AppIcon: View {
    let bundleID: String?

    var body: some View {
        Group {
            if let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "macwindow").resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}
```

- [ ] **Step 2: Viết MainFormView.swift (badge 9 đến 20)**

`Sources/ScreenRec/Views/MainFormView.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct MainFormView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            if let notice = model.notice { NoticeBanner(text: notice) { model.notice = nil } }

            // Badge 9, 10, 11
            GroupedSection(title: "Nguồn ghi", footer: nil) {
                Picker("Ghi gì", selection: $model.sourceKind) {
                    Label(SourceKind.display.title, systemImage: "display").tag(SourceKind.display)
                    Label(SourceKind.window.title, systemImage: "macwindow").tag(SourceKind.window)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if model.showDisplayPicker {
                    Picker("Màn hình", selection: $model.selectedDisplayID) {
                        ForEach(model.displays) { d in Text(d.label).tag(Optional(d.id)) }
                    }
                }
                if model.sourceKind == .window { WindowPicker(model: model) }
            }

            // Badge 12, 13
            GroupedSection(title: "Hình") {
                HStack(spacing: 10) {
                    ForEach(Quality.allCases, id: \.self) { q in
                        QualityCard(quality: q, selected: model.quality == q) { model.quality = q }
                    }
                }
                Toggle(isOn: $model.showsCursor) { Label("Hiện con trỏ chuột", systemImage: "cursorarrow") }
                    .toggleStyle(.switch)
            }

            // Badge 14, 15, 16
            GroupedSection(title: "Âm thanh") {
                HStack {
                    Label("Âm thanh hệ thống", systemImage: "speaker.wave.2")
                    Spacer()
                    Text("Luôn ghi").foregroundStyle(.secondary)
                }
                Toggle(isOn: Binding(get: { model.micSwitchOn }, set: { on in Task { await model.setMicEnabled(on) } })) {
                    Label("Ghi tiếng mic", systemImage: "mic")
                }
                .toggleStyle(.switch)
                .disabled(!model.micToggleEnabled)
                if model.micPermission == .denied {
                    Button(Msg.micPermissionMissing) { model.openMicSettings() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
                if model.micSwitchOn {
                    Picker("Micro", selection: $model.selectedMicID) {
                        ForEach(model.mics) { m in Text(m.label).tag(Optional(m.id)) }
                    }
                    .padding(.leading, 24)
                }
                Toggle(isOn: $model.exportMp3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Xuất thêm file mp3")
                        Text("Tiếng trộn, tiếng hệ thống, tiếng mic").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
            }

            // Badge 17, 18, 19
            GroupedSection(title: "Lưu vào") {
                HStack {
                    Image(systemName: "folder").foregroundStyle(.secondary).accessibilityHidden(true)
                    PathLink(url: model.saveFolder) { model.openSaveFolder() }
                    Spacer()
                    Button("Đổi…") {
                        if let url = FolderPicker.pick(startingAt: model.saveFolder) { model.chooseFolder(url) }
                    }
                }
                if let error = model.folderError { ErrorLine(error) }
            }
            if let line = model.diskLine {
                Text(line)
                    .font(.caption)
                    .foregroundStyle(model.diskWarning ? Color.srWarning : Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)
            }

            // Badge 20
            Button { Task { await model.startTapped() } } label: {
                HStack(spacing: 8) {
                    if model.phase == .starting {
                        ProgressView().controlSize(.small)
                    } else {
                        Circle().fill(.white).frame(width: 10, height: 10).accessibilityHidden(true)
                    }
                    Text("Bắt đầu ghi")
                    Text("↩").opacity(0.7).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.phase == .starting)
        }
        .padding(20)
    }
}

private struct QualityCard: View {
    let quality: Quality
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(quality.title).font(.headline)
                Text(quality.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.12) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct NoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.srWarning).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .accessibilityLabel("Đóng thông báo")
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.srWarning.opacity(0.12)))
    }
}
```

Xóa dòng `struct MainFormView ...` trong `Sources/ScreenRec/Views/Placeholders.swift`.

`diskLine` là thuộc tính tính từ `freeBytes` và `quality`, nên đổi chất lượng là badge 19 tự đổi số giờ.

- [ ] **Step 3: Build, chạy, đối chiếu prototype**

Run: `scripts/build-app.sh --debug && open build/ScreenRec.app`
Expected, kiểm từng điểm và chụp màn hình (`screencapture -x build/ready.png`):
- Đủ 4 nhóm Nguồn ghi, Hình, Âm thanh, Lưu vào, dòng dung lượng và nút Bắt đầu ghi, đúng chữ của prototype trạng thái "Sẵn sàng · toàn màn hình".
- Chọn "Một cửa sổ", bấm Bắt đầu ghi khi chưa chọn: viền ô chuyển đỏ và dòng "Chọn cửa sổ cần ghi.". Mở ô, gõ "chrome" thấy danh sách lọc, chọn một mục thì lỗi biến mất.
- Đổi Tiêu chuẩn/Nét thấy dòng dung lượng đổi số giờ.
- Tắt "Ghi tiếng mic" thì ô Micro ẩn.
- Đổi sang chế độ Tối của macOS, kiểm tra chữ đọc rõ.
- Thoát app, mở lại: các lựa chọn vẫn giữ (FR-15).

- [ ] **Step 4: Commit**

```bash
git add -A Sources/ScreenRec
git commit -m "feat: add ready-state main form and window picker" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 22: Màn Đang ghi, Đang tạo file, Đã lưu và toast sự cố

**Files:**
- Create: `Sources/ScreenRec/Views/RecordingView.swift`, `Sources/ScreenRec/Views/ProcessingView.swift`, `Sources/ScreenRec/Views/SavedView.swift`, `Sources/ScreenRec/Views/ToastView.swift`
- Delete: `Sources/ScreenRec/Views/Placeholders.swift`

**Interfaces:**
- Consumes: `AppModel`, `FinalizeStatus`, `SavedResult`, `SavedFile`, `OutputKind`, `Format`, `Msg`, `GroupedSection`, màu `sr*`.

- [ ] **Step 1: Viết RecordingView.swift (badge 21 đến 24)**

`Sources/ScreenRec/Views/RecordingView.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct RecordingView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paused: Bool { model.phase == .paused }

    var body: some View {
        VStack(spacing: 16) {
            // Badge 21, 22
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    RecDot(paused: paused, animate: !reduceMotion)
                    Text(paused ? "Tạm dừng" : "Đang ghi").font(.headline)
                }
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(Format.hms(model.elapsed(at: context.date)))
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .opacity(paused ? 0.45 : 1)
                        .accessibilityLabel("Thời gian đã ghi \(Format.hms(model.elapsed(at: context.date)))")
                }
                Label(model.recordingInfo, systemImage: model.sourceKind == .window ? "macwindow" : "display")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(model.recordingInfo)
            }
            .padding(.top, 8)

            // Badge 14 khi đang ghi
            GroupedSection(title: "Âm thanh") {
                HStack {
                    Label("Âm thanh hệ thống", systemImage: "speaker.wave.2")
                    Spacer()
                    Text("Đang ghi").foregroundStyle(.secondary)
                }
                Toggle(isOn: Binding(get: { model.micSwitchOn }, set: { _ in model.toggleMicMute() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.micStatusTitle)
                        if let name = model.recordingMicName {
                            Text(name).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .toggleStyle(.switch)
                .disabled(!model.micToggleEnabled)
            }

            // Badge 23, 24
            HStack(spacing: 10) {
                Button { model.togglePause() } label: {
                    Label(paused ? "Tiếp tục" : "Tạm dừng", systemImage: paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                Button { Task { await model.stopAndFinalize() } } label: {
                    Label("Dừng và lưu", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.srStopButton)
                .controlSize(.large)
            }

            Text("Cửa sổ ScreenRec không xuất hiện trong video. Thu nhỏ cửa sổ thì vẫn ghi tiếp.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }
}

private struct RecDot: View {
    let paused: Bool
    let animate: Bool
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(paused ? Color.secondary : Color.srRed)
            .frame(width: 10, height: 10)
            .opacity(dim && animate && !paused ? 0.3 : 1)
            .onAppear {
                guard animate else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true }
            }
            .accessibilityHidden(true)
    }
}
```

- [ ] **Step 2: Viết ProcessingView.swift (badge 25)**

`Sources/ScreenRec/Views/ProcessingView.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct ProcessingView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đang tạo file…").font(.title3.weight(.semibold))
            if let status = model.finalize {
                Text(Msg.processingSubtitle(duration: status.duration)).foregroundStyle(.secondary)
                ProgressView(value: status.overall) {
                    HStack {
                        Text(status.currentTitle)
                        Spacer()
                        Text("\(Int(status.fraction * 100))%").monospacedDigit()
                    }
                    .font(.callout)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(status.steps.enumerated()), id: \.offset) { index, kind in
                        HStack(spacing: 8) {
                            StepIcon(state: index < status.index ? .done : (index == status.index ? .active : .waiting))
                            Text(kind.stepTitle).foregroundStyle(index <= status.index ? .primary : .secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }
}

private struct StepIcon: View {
    enum StepState { case done, active, waiting }
    let state: StepState

    var body: some View {
        Group {
            switch state {
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .active: ProgressView().controlSize(.small)
            case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
```

- [ ] **Step 3: Viết SavedView.swift (badge 26 đến 29)**

`Sources/ScreenRec/Views/SavedView.swift`:

```swift
import ScreenRecCore
import SwiftUI

struct SavedView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let result = model.saved {
                // Badge 26
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(.green).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đã lưu bản ghi").font(.headline)
                        Text(result.subtitle).font(.callout).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle).help(result.folder.path)
                    }
                }
                // Badge 27
                GroupedSection(title: nil) {
                    ForEach(result.files, id: \.url) { file in
                        Button { model.open(file) } label: {
                            HStack(spacing: 8) {
                                Text(file.kind.badge)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15)))
                                Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(Format.fileSize(file.bytes)).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(file.url.path)
                    }
                }
                // Badge 28, 29
                HStack {
                    Button("Hiện trong Finder") { model.revealSaved() }
                    Spacer()
                    Button("Ghi bản mới") { model.newRecording() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
    }
}
```

- [ ] **Step 4: Viết ToastView.swift (badge 34)**

`Sources/ScreenRec/Views/ToastView.swift`:

```swift
import AppKit
import ScreenRecCore
import SwiftUI

struct ToastView: View {
    let text: String?

    var body: some View {
        if let text {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.srWarning).accessibilityHidden(true)
                Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 4, y: 2)
            .padding(.top, 8)
            .padding(.horizontal, 12)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onAppear {
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
        }
    }
}
```

Xóa `Sources/ScreenRec/Views/Placeholders.swift` (`git rm`).

- [ ] **Step 5: Build, ghi thử từ đầu tới cuối**

Run: `scripts/build-app.sh --debug && open build/ScreenRec.app`
Lần đầu sau mỗi lần build, macOS có thể hỏi lại quyền ghi màn hình vì chữ ký ad-hoc đổi; nếu quyền cũ kẹt, chạy `tccutil reset ScreenCapture io.github.sonvh33.screenrec` rồi cấp lại.
Expected, kiểm từng điểm:
- Mở một video YouTube có tiếng, bấm Bắt đầu ghi: chuyển sang màn Đang ghi, đồng hồ chạy, dòng thông tin dạng "Màn hình tích hợp · Tiêu chuẩn · mp3 bật".
- Nói vài câu, bấm Tạm dừng 3 giây (đồng hồ đứng, chữ "Tạm dừng"), Tiếp tục, tắt tiếng mic vài giây rồi bật lại.
- Bấm Dừng và lưu: thấy màn Đang tạo file với danh sách 4 bước, rồi màn Đã lưu bản ghi với 4 file.
- Bấm "Hiện trong Finder": Finder mở và chọn sẵn file mp4. Bấm tên mp4: QuickTime phát được, nghe cả tiếng YouTube lẫn tiếng mình, đoạn tạm dừng không có trong video, đoạn tắt mic chỉ còn tiếng YouTube.
- Mở `tieng-mic.mp3` trong QuickTime: chỉ có tiếng mình.
- Bấm "Ghi bản mới": về Sẵn sàng, lựa chọn giữ nguyên.
- Ghi một bản rồi bấm Dừng trong vòng 1 giây: thấy "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu."
- Ghi một cửa sổ TextEdit rồi đóng cửa sổ đó: toast "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi." và tự sang Đang tạo file.
- Đang ghi bấm Cmd+Q: hộp thoại "Đang ghi", chọn Tiếp tục ghi thì ghi tiếp, chọn Dừng và thoát thì tạo file xong mới thoát.
Chụp màn hình từng màn (`screencapture -x build/<tên>.png`) để so với prototype ở bước QA.

- [ ] **Step 6: Commit**

```bash
git add -A Sources/ScreenRec
git commit -m "feat: add recording, processing, saved screens and incident toast" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---
### Task 23: Lệnh cài install.sh, README, LICENSE

**Files:**
- Create: `install.sh`, `README.md`, `LICENSE`

**Interfaces:**
- Consumes: `build/ScreenRec.zip` (Task 19), khóa `saveFolder` của `Settings` (Task 5).
- Produces: `curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash [-s -- --folder <đường dẫn> | --uninstall]`. Biến môi trường để thử cục bộ: `SCREENREC_ZIP_URL` (thay link tải), `SCREENREC_DEST` (thay thư mục cài), cờ `--no-open`.

- [ ] **Step 1: Viết install.sh**

`install.sh`:

```bash
#!/usr/bin/env bash
# Cài ScreenRec từ GitHub Releases.
#   curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash
#   ... | bash -s -- --folder "$HOME/Movies/Hop"   # đặt sẵn thư mục lưu
#   ... | bash -s -- --uninstall                   # gỡ app (giữ nguyên các bản ghi)
set -euo pipefail

REPO="sonvh33/screen-recorder"
BUNDLE_ID="io.github.sonvh33.screenrec"
ZIP_URL="${SCREENREC_ZIP_URL:-https://github.com/$REPO/releases/latest/download/ScreenRec.zip}"
FOLDER=""
UNINSTALL=0
OPEN_APP=1

while [ $# -gt 0 ]; do
  case "$1" in
    --folder) FOLDER="${2:?Thiếu đường dẫn sau --folder}"; shift 2 ;;
    --uninstall) UNINSTALL=1; shift ;;
    --no-open) OPEN_APP=0; shift ;;
    -h|--help) sed -n '2,5p' "$0" 2>/dev/null || true; exit 0 ;;
    *) echo "Không hiểu tùy chọn: $1" >&2; exit 1 ;;
  esac
done

major="$(sw_vers -productVersion | cut -d. -f1)"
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
  rm -rf "/Applications/ScreenRec.app" "$HOME/Applications/ScreenRec.app" "$DEST/ScreenRec.app"
  defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset All "$BUNDLE_ID" >/dev/null 2>&1 || true
  echo "Đã gỡ ScreenRec. Các bản ghi trong thư mục lưu vẫn còn nguyên."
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
rm -rf "$DEST/ScreenRec.app"
mv "$TMP/ScreenRec.app" "$DEST/ScreenRec.app"
xattr -dr com.apple.quarantine "$DEST/ScreenRec.app" 2>/dev/null || true

if [ -n "$FOLDER" ]; then
  mkdir -p "$FOLDER"
  ABS="$(cd "$FOLDER" && pwd)"
  defaults write "$BUNDLE_ID" saveFolder "$ABS"
  echo "Thư mục lưu: $ABS"
fi

echo "Đã cài ScreenRec vào $DEST."
if [ "$OPEN_APP" -eq 1 ]; then open "$DEST/ScreenRec.app"; fi
```

Run: `chmod +x install.sh && bash -n install.sh`
Expected: không in gì (cú pháp đúng).

- [ ] **Step 2: Thử cài cục bộ bằng zip vừa build**

Run:

```bash
scripts/build-app.sh && scripts/make-dmg.sh
T="$(mktemp -d)"
SCREENREC_ZIP_URL="file://$PWD/build/ScreenRec.zip" SCREENREC_DEST="$T/apps" bash install.sh --folder "$T/rec" --no-open
ls "$T/apps" && defaults read io.github.sonvh33.screenrec saveFolder
codesign --verify --strict "$T/apps/ScreenRec.app" && echo "chữ ký còn nguyên"
defaults delete io.github.sonvh33.screenrec saveFolder
SCREENREC_DEST="$T/apps" bash install.sh --uninstall
ls "$T/apps"
```

Expected: `ScreenRec.app`, đường dẫn `.../rec`, `chữ ký còn nguyên`, `Đã gỡ ScreenRec...`, và lần `ls` cuối không còn `ScreenRec.app`. Lưu ý lệnh gỡ có `defaults delete` và `tccutil reset` cho bundle id của ScreenRec trên máy này, nên chạy lại màn Cài đặt lần đầu là bình thường.

- [ ] **Step 3: Viết LICENSE**

`LICENSE`:

```
MIT License

Copyright (c) 2026 sonvh33

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

Sources/CLame contains LAME 3.100, licensed under the GNU Lesser General Public
License version 2 (see Sources/CLame/COPYING).
```

- [ ] **Step 4: Viết README.md**

`README.md`:

````markdown
# ScreenRec

App ghi màn hình cho macOS 15 trở lên. Ghi cả màn hình hoặc một cửa sổ, kèm âm thanh hệ thống và tiếng mic nếu bật. Bấm Dừng là có file mp4 với tiếng trộn của cả hai, cùng các file mp3 tách riêng để chép lời hoặc cắt ghép.

Không cần cài driver âm thanh ảo hay ffmpeg. Chạy được trên Mac chip Apple và chip Intel.

## Cài đặt

### Cách 1: một lệnh trong Terminal

```bash
curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash
```

Muốn đặt sẵn thư mục lưu bản ghi:

```bash
curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash -s -- --folder "$HOME/Movies/Hop"
```

App được cài vào `/Applications` (hoặc `~/Applications` nếu không có quyền ghi) rồi tự mở.

### Cách 2: file dmg

1. Tải `ScreenRec.dmg` ở trang [Releases](https://github.com/sonvh33/screen-recorder/releases/latest).
2. Mở file, kéo ScreenRec vào Applications.
3. Lần mở đầu, macOS báo không mở được vì app chưa được Apple công chứng (app ký ad-hoc, không qua tài khoản Apple Developer). Vào System Settings > Privacy & Security, kéo xuống phần Security, bấm Open Anyway, rồi mở lại app.

## Lần mở đầu

Màn Cài đặt hỏi thư mục tự lưu (mặc định `~/Movies/ScreenRec`) và xin hai quyền:

- Screen & System Audio Recording: bắt buộc, dùng cho cả hình và âm thanh hệ thống. Cấp xong, macOS yêu cầu mở lại app.
- Microphone: chỉ cần khi muốn ghi tiếng mình.

## Dùng

Chọn ghi toàn màn hình hay một cửa sổ, chọn chất lượng (Tiêu chuẩn 1080p 30 fps hoặc Nét độ phân giải gốc 60 fps), bật hoặc tắt mic, rồi bấm Bắt đầu ghi (hoặc phím Return). Khi đang ghi có thể tạm dừng và tắt tiếng mic. Cửa sổ ScreenRec không xuất hiện trong video.

Mỗi lần ghi tạo ra:

| File | Nội dung |
|---|---|
| `ScreenRec 2026-12-16 14-30-05.mp4` | Hình và tiếng trộn hệ thống + mic |
| `... - tieng-tron.mp3` | Tiếng trộn, giống tiếng trong mp4 (chỉ khi có ghi mic) |
| `... - tieng-he-thong.mp3` | Chỉ tiếng phát ra từ máy |
| `... - tieng-mic.mp3` | Chỉ tiếng mic (chỉ khi có ghi mic) |

Tắt "Xuất thêm file mp3" thì chỉ có file mp4.

Nếu app bị tắt đột ngột khi đang ghi, lần mở sau ScreenRec hỏi khôi phục phần đã ghi.

## Cập nhật và gỡ cài

Cập nhật: chạy lại lệnh cài. Gỡ cài:

```bash
curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash -s -- --uninstall
```

Các bản ghi trong thư mục lưu được giữ nguyên.

## Hạn chế đã biết

- Mỗi lần cập nhật, macOS có thể hỏi lại quyền ghi màn hình, vì app ký ad-hoc nên mỗi bản có chữ ký khác nhau.
- macOS định kỳ hỏi lại có cho ScreenRec tiếp tục ghi màn hình không. Đây là hành vi của hệ điều hành.
- Phím Tab chỉ đi qua mọi nút khi bật Keyboard navigation trong System Settings > Keyboard.

## Build từ mã nguồn

Cần Swift 6 (Command Line Tools hoặc Xcode) trên macOS 15 trở lên.

```bash
scripts/test.sh          # chạy test
scripts/build-app.sh     # build/ScreenRec.app, universal, ký ad-hoc
scripts/make-dmg.sh      # build/ScreenRec.dmg và build/ScreenRec.zip
```

## Giấy phép

Mã của ScreenRec theo giấy phép MIT. Thư mục `Sources/CLame` chứa LAME 3.100 theo giấy phép LGPL 2.
````

- [ ] **Step 5: Commit**

```bash
git add install.sh README.md LICENSE
git commit -m "docs: add installer script, README and license" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 24: GitHub Actions tạo Release

**Files:**
- Create: `.github/workflows/release.yml`

**Interfaces:**
- Consumes: `scripts/test.sh`, `scripts/build-app.sh`, `scripts/make-dmg.sh`.
- Produces: đẩy tag `v*` lên GitHub thì có Release đính kèm `ScreenRec.dmg` và `ScreenRec.zip` (link `releases/latest/download/ScreenRec.zip` mà `install.sh` dùng).

- [ ] **Step 1: Viết release.yml**

`.github/workflows/release.yml`:

```yaml
name: release

on:
  push:
    tags: ["v*"]

permissions:
  contents: write

jobs:
  build:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4
      - name: Swift version
        run: swift --version
      - name: Test
        run: scripts/test.sh
      - name: Build app
        run: VERSION="${GITHUB_REF_NAME#v}" scripts/build-app.sh
      - name: Make dmg and zip
        run: scripts/make-dmg.sh
      - name: Publish release
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          gh release create "$GITHUB_REF_NAME" build/ScreenRec.dmg build/ScreenRec.zip \
            --title "ScreenRec $GITHUB_REF_NAME" --generate-notes
```

GitHub Actions tự đặt `CI=true`, nên các test cần bộ mã hóa H.264 tự tắt (`Env.hasVideoEncoder`).

- [ ] **Step 2: Kiểm tra cú pháp YAML**

Run: `ruby -ryaml -e 'YAML.load_file(".github/workflows/release.yml"); puts "ok"'`
Expected: `ok`.

- [ ] **Step 3: Chạy giả lập luồng CI trên máy**

Run: `CI=true scripts/test.sh && VERSION=0.0.1 scripts/build-app.sh && scripts/make-dmg.sh`
Expected: test PASS (các suite cần H.264 báo skipped), build và dmg thành công, `Info.plist` trong app có phiên bản `0.0.1` (`/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" build/ScreenRec.app/Contents/Info.plist`).

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/release.yml
git commit -m "ci: build and publish release on version tags" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 25: Kiểm thử thủ công, /qa, phát hành v1.0.0

Task này có bước đưa repo lên GitHub công khai. Chỉ làm bước đó khi user nói đồng ý trong chat.

**Files:**
- Create: `docs/qa/2026-12-16-manual-checklist.md`, `docs/images/open-anyway.png`
- Modify: `README.md` (chèn ảnh Open Anyway), các file cần sửa theo kết quả QA

- [ ] **Step 1: Chạy checklist thủ công và ghi kết quả**

Build bản release (`scripts/build-app.sh && open build/ScreenRec.app`), làm từng mục và ghi Đạt/Không đạt kèm ghi chú vào `docs/qa/2026-12-16-manual-checklist.md`:

| # | Mục kiểm | Cách kiểm | Kỳ vọng |
|---|---|---|---|
| 1 | Tiếng hệ thống | Phát YouTube, ghi 1 phút | mp4 và tieng-he-thong.mp3 có tiếng YouTube |
| 2 | Tiếng mic | Nói vào mic, ghi 1 phút | tieng-mic.mp3 có tiếng mình, mp4 có cả hai |
| 3 | Họp thật | Gọi Google Meet 10 phút với một người khác | Nghe rõ cả hai bên trong mp4 |
| 4 | Tạm dừng | Tạm dừng 3 lần trong 2 phút | Video liền mạch, đồng hồ khớp độ dài file |
| 5 | Tắt mic giữa chừng | Tắt mic 20 giây | Đoạn đó tieng-mic.mp3 im lặng, mp4 chỉ còn tiếng máy |
| 6 | Ghi cửa sổ rồi đóng | Ghi TextEdit, đóng cửa sổ | Toast BR-13 câu 1, file được lưu |
| 7 | Rút AirPods | Ghi bằng mic AirPods, cất AirPods vào hộp | Ghi tiếp, toast BR-13 câu 3, công tắc mic khóa |
| 8 | Nét 60 fps | Ghi 1 phút mức Nét trên màn Retina | Video độ phân giải gốc, 60 fps (`mdls -name kMDItemFrameRate`) |
| 9 | Ghi 1 giờ | Tiêu chuẩn, 1 giờ | Tạo file dưới 3 phút (NFR-06), cỡ file khoảng 1,2 GB (NFR-04) |
| 10 | Ghi 3 giờ | Tiêu chuẩn, 3 giờ | Vỗ tay ở phút cuối: tiếng và hình lệch dưới 100 ms (NFR-02) |
| 11 | CPU | Activity Monitor trong 10 phút ghi Tiêu chuẩn | Trung bình dưới 15% (NFR-03) |
| 12 | Sập app | `kill -9` tiến trình ScreenRec khi đang ghi 2 phút, mở lại | Hộp thoại khôi phục, file khôi phục mất tối đa 10 giây cuối (NFR-05) |
| 13 | Đĩa dưới 2 GB | `hdiutil create -size 1.5g -fs APFS -volname Nho /tmp/nho.dmg && hdiutil attach /tmp/nho.dmg`, chọn `/Volumes/Nho` làm thư mục lưu | Hộp thoại "Ổ đĩa sắp đầy"; ghi tiếp tới dưới 500 MB thì tự dừng với toast BR-13 câu 4 |
| 14 | Trình phát | Mở mp4 bằng QuickTime, VLC, Chrome, gửi AirDrop sang iPhone | Đều phát được và có tiếng |
| 15 | Sáng/Tối | Đổi giao diện macOS | Mọi màn đọc rõ |
| 16 | VoiceOver, bàn phím | Bật VoiceOver (Cmd+F5), đi bằng Tab | Đọc đúng nhãn, Return kích hoạt nút chính |
| 17 | Cài trên Mac khác | Cài bằng dmg và bằng lệnh curl trên một Mac khác | Mở được, cấp quyền xong ghi được ngay |

Mục 10 và 17 cần user làm hoặc cần máy khác: ghi rõ trong file là chờ user nếu chưa làm được.

- [ ] **Step 2: Chạy /qa**

Gọi skill `qa` với yêu cầu: kiểm ScreenRec ba lượt UI (so với prototype `docs/prototype/screenrec-prototype.html`, dùng ảnh chụp các màn ở Task 20 đến 22), UX (luồng ghi đạt mục tiêu ở cả 12 trạng thái của prototype), Function (BR-01 đến BR-17). Sửa các lỗi QA tìm ra, mỗi lỗi một commit có test nếu là lỗi logic.

- [ ] **Step 3: Chụp ảnh hướng dẫn Open Anyway cho README**

Trên Mac khác (mục 17), khi macOS chặn app từ dmg, chụp màn System Settings > Privacy & Security có nút Open Anyway, lưu `docs/images/open-anyway.png`. Chèn vào README ngay dưới bước 3 của "Cách 2":

```markdown
   ![Nút Open Anyway trong System Settings](docs/images/open-anyway.png)
```

- [ ] **Step 4: Commit kết quả QA**

```bash
git add docs/qa docs/images README.md
git commit -m "docs: record manual QA results" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 5: Hỏi user trước khi đưa lên GitHub**

Hỏi user trong chat: "Tạo repo công khai sonvh33/screen-recorder, đẩy nhánh main và tag v1.0.0 để GitHub Actions tạo Release?". Chỉ làm Step 6 khi user đồng ý.

- [ ] **Step 6: Tạo repo, đẩy code và tag**

```bash
gh repo create sonvh33/screen-recorder --public --source . --remote origin --push
git tag v1.0.0
git push origin v1.0.0
gh run watch --exit-status "$(gh run list --workflow release.yml --limit 1 --json databaseId -q '.[0].databaseId')"
gh release view v1.0.0
```

Expected: workflow xanh, Release v1.0.0 có `ScreenRec.dmg` và `ScreenRec.zip`.

- [ ] **Step 7: Thử lệnh cài thật**

Run: `curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash`
Expected: tải từ Release, cài vào `/Applications`, app mở lên màn chính (máy này đã thiết lập) hoặc màn Cài đặt (máy mới).
