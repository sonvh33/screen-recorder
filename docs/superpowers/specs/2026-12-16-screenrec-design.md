# ScreenRec: spec thiết kế

- Ngày: 2026-12-16
- Trạng thái: đã duyệt (2026-12-16)
- Prototype đã duyệt: [docs/prototype/screenrec-prototype.html](../../prototype/screenrec-prototype.html). Prototype là nguồn chuẩn cho giao diện, câu chữ và business rule (BR-01 đến BR-17). Spec này không chép lại toàn bộ bảng UI Description, chỉ dẫn số badge và mã BR.

## 1. Bối cảnh và mục tiêu

| BACCM | Nội dung |
|---|---|
| Need | Ghi lại họp online, video hướng dẫn, bằng chứng test trên Mac, có cả tiếng người khác (âm thanh hệ thống) lẫn tiếng mình (mic). |
| Change | Một app macOS riêng, cài được lên bất kỳ Mac nào từ GitHub, không cần driver âm thanh ảo hay ffmpeg. |
| Solution | App SwiftUI dùng ScreenCaptureKit để ghi, AVFoundation để ghép file, LAME để xuất mp3. |
| Stakeholder | Người dùng chính (chủ repo) và những ai được gửi link cài. |
| Value | Bấm Dừng là có mp4 phát được ở mọi nơi và mp3 tách sẵn để chép lời hoặc cắt ghép. |
| Context | macOS 15 trở lên, chip Apple và Intel. Không có tài khoản Apple Developer nên app ký ad-hoc. Máy dev chỉ có Command Line Tools (Swift 6.3, SDK 26.5), không có Xcode. |

Tiêu chí xong:

1. Ghi 1 giờ họp Zoom/Meet ra mp4 nghe rõ cả hai bên, kèm 3 file mp3 đúng nội dung.
2. App tắt đột ngột giữa chừng vẫn khôi phục được phần đã ghi.
3. Một Mac khác cài được bằng dmg hoặc một lệnh Terminal, mở lên ghi được ngay sau khi cấp quyền.

## 2. Phạm vi

Trong phạm vi bản 1.0:

- Ghi toàn màn hình (chọn màn hình nếu có nhiều) hoặc một cửa sổ.
- Hai mức chất lượng: Tiêu chuẩn (1080p, 30 fps), Nét (độ phân giải gốc, 60 fps).
- Bật/tắt con trỏ chuột trong video.
- Âm thanh hệ thống luôn ghi. Mic tùy chọn, chọn được micro.
- Tạm dừng/tiếp tục, tắt/bật tiếng mic khi đang ghi.
- Xuất mp4 (hình + tiếng trộn) và tùy chọn 3 file mp3.
- Màn cài đặt lần đầu: chọn thư mục tự lưu, cấp quyền.
- Khôi phục bản ghi dở sau sự cố.
- Đóng gói `.app` universal, `.dmg`, `.zip`, lệnh cài `install.sh`, GitHub Actions tạo Release.

Ngoài phạm vi: kéo chọn vùng ghi, phím tắt toàn cục, đếm ngược, webcam, thanh đo âm lượng, cắt sửa video, tự động cập nhật, thông báo của macOS, đa ngôn ngữ (chỉ tiếng Việt), ký Developer ID và notarize.

## 3. Quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| D1 | Swift + SwiftUI + ScreenCaptureKit, không Electron, không ffmpeg | Lấy được âm thanh hệ thống không cần driver ảo, app nhẹ, máy khác không phải cài thêm gì. |
| D2 | macOS 15 trở lên | ScreenCaptureKit chỉ ghi được mic từ macOS 15. |
| D3 | mp4 chỉ có 1 track tiếng là bản trộn, mã hóa AAC | Phát được ở mọi trình phát, không bao giờ câm (BR-11). |
| D4 | 3 file mp3 riêng: trộn, hệ thống, mic. Không mic thì chỉ xuất mp3 hệ thống | Theo yêu cầu, Q1 đã chốt (BR-10). |
| D5 | Mã hóa mp3 bằng LAME, vendored dạng C target trong SwiftPM | Apple không có bộ mã hóa mp3. Repo công khai nên LGPL không vướng. |
| D6 | Video H.264, bộ mã hóa phần cứng | Tương thích rộng nhất, nhẹ CPU khi ghi lâu. |
| D7 | Ghi trước ra file trung gian phân mảnh, bấm Dừng mới ghép ra mp4/mp3 | Chống mất dữ liệu khi sập, tách phần ghi (thời gian thực) khỏi phần trộn và mã hóa mp3 (chạy sau). |
| D8 | Giao diện là cửa sổ nhỏ theo phong cách form chia nhóm của macOS, theo Sáng/Tối của máy | Đã duyệt ở prototype. |
| D9 | Ký ad-hoc, phát hành qua GitHub Releases của repo công khai | Không có tài khoản Apple Developer. |
| D10 | Kiểm thử tự động bằng Swift Testing | Command Line Tools có Swift Testing, không có XCTest. |
| D11 | Không gửi thông báo của macOS, mọi thông báo nằm trong cửa sổ app | Q3 đã chốt. |

## 4. Yêu cầu chức năng

Mã badge và BR tham chiếu prototype.

| Mã | Yêu cầu | Badge / BR |
|---|---|---|
| FR-01 | Lần mở đầu hiện màn Cài đặt: chọn thư mục tự lưu (mặc định `~/Movies/ScreenRec`, hoặc giá trị lệnh cài truyền vào), xem và xin quyền ghi màn hình, quyền micro. Lần sau vào thẳng màn chính. | 1 đến 8, BR-01 đến BR-03 |
| FR-02 | Chọn nguồn: Toàn màn hình (popup màn hình chỉ hiện khi có từ 2 màn hình) hoặc Một cửa sổ (ô chọn có lọc, không gồm cửa sổ của ScreenRec và cửa sổ không tiêu đề). | 9 đến 11, BR-05 |
| FR-03 | Chọn chất lượng Tiêu chuẩn hoặc Nét. | 12 |
| FR-04 | Bật/tắt con trỏ chuột trong video, mặc định bật. | 13, BR-06 |
| FR-05 | Bật/tắt ghi mic, chọn micro trong danh sách tự cập nhật. | 14, 15, BR-03 |
| FR-06 | Bật/tắt xuất mp3, mặc định bật. | 16, BR-10 |
| FR-07 | Hiện và đổi thư mục lưu, bấm vào mở Finder. Hiện dung lượng trống và số giờ ghi ước tính. | 17 đến 19, BR-01 |
| FR-08 | Bắt đầu ghi sau khi qua kiểm tra theo thứ tự BR-04. Cửa sổ và tiếng của ScreenRec không có trong bản ghi. | 20, BR-04, BR-06 |
| FR-09 | Khi đang ghi: đồng hồ chỉ đếm thời gian thực ghi, tạm dừng/tiếp tục, tắt/bật tiếng mic (chỉ khi lúc bắt đầu đã bật mic), dừng và lưu. | 21 đến 24, BR-07, BR-08, BR-12 |
| FR-10 | Khi dừng: tạo mp4 và các mp3 theo BR-10, hiện tiến trình theo từng file, rồi hiện danh sách file đã lưu, nút Hiện trong Finder, Ghi bản mới. | 25 đến 29, BR-09 đến BR-11, BR-16 |
| FR-11 | Xử lý sự cố khi đang ghi: nguồn mất, màn hình rút, mic ngắt, đĩa dưới 500 MB. | 34, BR-13 |
| FR-12 | Khôi phục bản ghi dở khi mở app. | 32, BR-14 |
| FR-13 | Thoát hoặc đóng cửa sổ khi đang ghi thì hỏi lại, lưu xong mới thoát. | 33, BR-15 |
| FR-14 | Hộp thoại thiếu quyền ghi màn hình, ổ đĩa dưới 2 GB. | 30, 31, BR-02, BR-04 |
| FR-15 | Nhớ mọi lựa chọn (nguồn, chất lượng, con trỏ, mic, micro, mp3, thư mục) cho lần sau. | BR-01 và các dòng Default Value |

## 5. Yêu cầu phi chức năng

| Mã | Yêu cầu | Cách kiểm |
|---|---|---|
| NFR-01 | Chạy trên macOS 15.0 trở lên, chip Apple và Intel (binary universal). | `lipo -archs` ra `x86_64 arm64`; mở được trên máy macOS 15. |
| NFR-02 | Ghi liên tục ít nhất 3 giờ ở mức Tiêu chuẩn không rớt hình, không lệch tiếng quá 100 ms ở cuối file. | Ghi thử 3 giờ, so tiếng vỗ tay với hình ở phút cuối. |
| NFR-03 | CPU trung bình khi ghi mức Tiêu chuẩn dưới 15% trên Mac chip M1 trở lên. | Activity Monitor trong lúc ghi 10 phút. |
| NFR-04 | Dung lượng ước tính: Tiêu chuẩn khoảng 1,2 GB/giờ, Nét khoảng 4 GB/giờ trên màn Retina. Con số hiển thị ở badge 19 lấy theo hằng số này. | Đo file thật, chỉnh hằng số nếu lệch quá 30%. |
| NFR-05 | Mất tối đa 10 giây dữ liệu cuối khi app sập hoặc mất điện. | Kill app giữa chừng, khôi phục, kiểm tra độ dài. |
| NFR-06 | Bước tạo file của bản ghi 1 giờ xong dưới 3 phút trên Mac chip M1. | Đo thời gian bước Đang tạo file. |
| NFR-07 | Giao diện theo Sáng/Tối của macOS, đi được bằng bàn phím, có nhãn cho VoiceOver, tương phản chữ từ 4.5:1. | Rà theo checklist BR-17. |
| NFR-08 | App sau đóng gói dưới 15 MB. | Kích thước `.app`. |

## 6. Kiến trúc

### 6.1 Sơ đồ khối

```
┌──────────────────────────── ScreenRec.app ─────────────────────────────┐
│                                                                        │
│  UI (SwiftUI)                                                          │
│   SetupView · MainView · RecordingView · ProcessingView · SavedView    │
│   AlertsAndToasts                                                      │
│            │ binds to                                                  │
│            ▼                                                           │
│  AppModel (@MainActor, @Observable): state machine + Settings          │
│     │          │            │              │             │             │
│     ▼          ▼            ▼              ▼             ▼             │
│  Permissions  SourceCatalog  MicCatalog   DiskMonitor   RecoveryStore  │
│                                                                        │
│     │ start/pause/resume/stop                                          │
│     ▼                                                                  │
│  RecordingSession ──► CaptureEngine (SCStream: screen, audio, mic)     │
│        │                    │ sample buffers                           │
│        │                    ▼                                          │
│        │              TimelineMapper (pause offset, mute, gap fill)    │
│        │                    │                                          │
│        │                    ▼                                          │
│        └────────────► IntermediateWriter (AVAssetWriter, .mov phân     │
│                         mảnh: video H.264 + system AAC + mic AAC)      │
│                                                                        │
│  Finalizer ──► Mp4Composer (video passthrough + AAC mix)               │
│            └─► Mp3Exporter ──► LameEncoder (C target CLame)            │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.2 Các thành phần

Mỗi thành phần một file (hoặc một thư mục nhỏ), giao tiếp qua protocol để test được không cần quyền ghi màn hình thật.

| Thành phần | Trách nhiệm | Phụ thuộc |
|---|---|---|
| `AppModel` | State machine của app (xem 6.3), giữ `Settings`, điều phối kiểm tra BR-04, chuyển lỗi thành câu thông báo đúng chữ. | Tất cả protocol bên dưới |
| `Settings` | Đọc/ghi lựa chọn vào `UserDefaults` (suite theo bundle id). Có khóa `saveFolder` để lệnh cài ghi sẵn. | UserDefaults |
| `Permissions` | `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess` cho ghi màn hình, `AVCaptureDevice.authorizationStatus(for: .audio)` cho mic, mở đúng mục System Settings. | CoreGraphics, AVFoundation |
| `SourceCatalog` | Liệt kê màn hình và cửa sổ qua `SCShareableContent`, lọc bỏ app mình và cửa sổ không tiêu đề, theo dõi cắm/rút màn hình. | ScreenCaptureKit |
| `MicCatalog` | Liệt kê micro qua `AVCaptureDevice.DiscoverySession` (microphone, external), xác định micro mặc định, phát sự kiện khi cắm/rút. | AVFoundation |
| `DiskMonitor` | Đọc dung lượng trống của ổ chứa thư mục lưu (`volumeAvailableCapacityForImportantUsage`), ước tính số giờ, kiểm tra 2 GB và 500 MB. | Foundation |
| `CaptureEngine` | Tạo `SCContentFilter` và `SCStreamConfiguration`, chạy `SCStream` với 3 output: `.screen`, `.audio`, `.microphone`. Báo lỗi stream (nguồn mất, màn hình rút). | ScreenCaptureKit |
| `TimelineMapper` | Logic thuần, không phụ thuộc framework: ánh xạ thời gian gốc sang thời gian file khi có tạm dừng, đánh dấu đoạn tắt mic, sinh đoạn im lặng để lấp khoảng trống. | Không |
| `IntermediateWriter` | Ghi `AVAssetWriter` ra `.mov` phân mảnh trong thư mục tạm, 3 track. Ghi kèm `session.json` mô tả lần ghi. | AVFoundation |
| `RecoveryStore` | Quản lý thư mục tạm `.screenrec-tmp/<id>/` trong thư mục lưu, tìm bản ghi dở khi mở app, xóa sau khi tạo file thành công. | Foundation |
| `Finalizer` | Từ file trung gian tạo ra các file đầu ra theo `OutputPlan`, báo tiến trình từng bước. | `Mp4Composer`, `Mp3Exporter` |
| `OutputPlan` | Logic thuần: từ lựa chọn (mp3 bật/tắt, có mic không) và tên gốc ra danh sách file cần tạo, xử lý trùng tên `(2)`, `(3)`. | Không |
| `Mp4Composer` | `AVAssetReader` đọc video passthrough, `AVAssetReaderAudioMixOutput` trộn 2 track tiếng thành PCM rồi `AVAssetWriter` mã hóa AAC, ghi `.mp4`. | AVFoundation |
| `Mp3Exporter` | Đọc PCM (bản trộn, track hệ thống, track mic) rồi đẩy qua `LameEncoder` ra `.mp3`. Chạy tuần tự sau Mp4Composer, mỗi file một lượt đọc. | AVFoundation, `LameEncoder` |
| `LameEncoder` | Bọc Swift quanh thư viện LAME: stereo, 48 kHz, CBR 192 kbps. | `CLame` (C target) |

### 6.3 State machine của AppModel

| Từ | Sự kiện | Sang | Ghi chú |
|---|---|---|---|
| (mở app) | Chưa thiết lập | `setup` | |
| (mở app) | Đã thiết lập, có bản ghi dở | `ready` + hộp thoại khôi phục | BR-14 |
| (mở app) | Đã thiết lập, không có bản dở | `ready` | |
| `setup` | Bắt đầu dùng | `ready` | Lưu thư mục, đánh dấu đã thiết lập |
| `ready` | Bắt đầu ghi, qua BR-04 | `starting` | Nút ở trạng thái loading |
| `ready` | Khôi phục (từ hộp thoại) | `finalizing` | Dùng file trung gian cũ |
| `starting` | Stream chạy | `recording` | Đồng hồ bắt đầu |
| `starting` | Stream lỗi | `ready` | Báo lỗi tương ứng |
| `recording` | Tạm dừng | `paused` | BR-07 |
| `paused` | Tiếp tục | `recording` | |
| `recording`, `paused` | Dừng và lưu, hoặc sự cố BR-13 cần dừng | `finalizing` | Dưới 1 giây thì về `ready` (BR-12) |
| `finalizing` | Xong | `saved` | |
| `finalizing` | Lỗi | `ready` | Giữ bản dở (BR-16) |
| `saved` | Ghi bản mới | `ready` | Giữ lựa chọn cũ |

Hộp thoại (thiếu quyền, đĩa đầy, thoát khi đang ghi) và toast sự cố là lớp phủ, không phải state riêng.

### 6.4 Luồng dữ liệu khi ghi

1. `AppModel` kiểm tra BR-04 theo thứ tự: quyền, chọn cửa sổ, thư mục ghi được, dung lượng.
2. `RecoveryStore` tạo `.screenrec-tmp/<yyyyMMdd-HHmmss>/`, ghi `session.json`: giờ bắt đầu, nguồn, chất lượng, có mic không, mp3 bật không, tên gốc.
3. `CaptureEngine` cấu hình:
   - Toàn màn hình: `SCContentFilter(display:, excludingApplications: [ScreenRec], exceptingWindows: [])`.
   - Một cửa sổ: `SCContentFilter(desktopIndependentWindow:)`.
   - `showsCursor` theo FR-04. `capturesAudio = true`, `excludesCurrentProcessAudio = true`, `sampleRate = 48000`, `channelCount = 2`.
   - Mic: `captureMicrophone = true`, `microphoneCaptureDeviceID` theo micro đã chọn.
   - Tiêu chuẩn: chiều rộng 1920 (giữ tỷ lệ, không phóng to nếu nguồn nhỏ hơn), `minimumFrameInterval` 1/30. Nét: kích thước pixel gốc, 1/60.
4. Mỗi sample buffer đi qua `TimelineMapper`:
   - Đang tạm dừng: bỏ buffer.
   - Sau khi tiếp tục: trừ tổng thời gian đã tạm dừng khỏi timestamp, cùng một độ lệch cho cả 3 track.
   - Mic đang tắt tiếng: thay buffer mic bằng buffer im lặng cùng độ dài và timestamp.
   - Track tiếng không có buffer quá 100 ms so với đồng hồ video (máy im, mic bị rút): chèn buffer im lặng để track liền mạch. Nhờ vậy bản trộn và các mp3 luôn dài bằng video.
5. `IntermediateWriter` ghi 3 track: video H.264 (Tiêu chuẩn 2,5 Mbps; Nét = rộng × cao × fps × 0,025 bit, tối đa 16 Mbps, ví dụ màn 3024 × 1964 ở 60 fps ra khoảng 8,9 Mbps), tiếng hệ thống AAC 48 kHz stereo 192 kbps, tiếng mic AAC 48 kHz stereo 192 kbps (mic mono nhân đôi kênh). `movieFragmentInterval` 10 giây để đáp ứng NFR-05.
6. Không có mic: không tạo track mic.

### 6.5 Luồng dữ liệu khi dừng

1. `CaptureEngine` dừng stream, `IntermediateWriter` gọi `finishWriting`.
2. Bản ghi dưới 1 giây: xóa thư mục tạm, báo BR-12, về `ready`.
3. `OutputPlan` lập danh sách file theo BR-09, BR-10.
4. `Mp4Composer`: video passthrough (không mã hóa lại), tiếng là bản trộn hai track (âm lượng mỗi track 1.0, xem rủi ro R4), AAC 192 kbps, ghi `.mp4` với cờ tối ưu phát mạng (`shouldOptimizeForNetworkUse`).
5. `Mp3Exporter` (nếu bật): bản trộn, tiếng hệ thống, tiếng mic, mỗi file một lượt đọc PCM.
6. Báo tiến trình theo phần trăm thời lượng đã xử lý của từng bước.
7. Thành công: xóa thư mục tạm, sang `saved`. Lỗi: giữ thư mục tạm, báo BR-16.

### 6.6 Khôi phục (BR-14)

- Khi mở app, `RecoveryStore` tìm `.screenrec-tmp/*/session.json` trong thư mục lưu hiện tại.
- File `.mov` phân mảnh bị cắt ngang vẫn đọc được đến mảnh cuối cùng đã ghi. Finalizer dùng chung cho khôi phục, với lựa chọn mp3 hiện tại.
- "Xóa bản ghi dở" hỏi xác nhận lần nữa rồi mới xóa thư mục tạm.
- File trung gian hỏng tới mức không đọc được: báo BR-16 và giữ nguyên thư mục để người dùng tự xử lý.

### 6.7 Sự cố khi đang ghi (BR-13)

| Sự cố | Nhận biết | Xử lý |
|---|---|---|
| Cửa sổ đang ghi bị đóng | `SCStreamDelegate` báo lỗi stream dừng | Sang `finalizing`, toast câu 1 |
| Màn hình bị rút | Lỗi stream hoặc `SourceCatalog` báo màn hình biến mất | Sang `finalizing`, toast câu 2 |
| Mic bị ngắt | `MicCatalog` báo thiết bị biến mất, buffer mic ngừng | Ghi tiếp, `TimelineMapper` lấp im lặng, khóa công tắc mic, toast câu 3 |
| Đĩa dưới 500 MB | `DiskMonitor` kiểm tra mỗi 10 giây khi đang ghi | Sang `finalizing`, toast câu 4 |
| App bị tắt (Cmd+Q, đóng cửa sổ) | `applicationShouldTerminate` trả về `.terminateLater` | Hộp thoại BR-15 |

## 7. Cấu trúc thư mục

```
screen-recorder/
├── Package.swift                 # SwiftPM: executable ScreenRec, library ScreenRecCore, C target CLame, test target
├── Sources/
│   ├── ScreenRec/                # @main App, các View SwiftUI
│   ├── ScreenRecCore/            # AppModel, Settings, capture, writer, finalizer, catalogs
│   └── CLame/                    # mã nguồn LAME vendored + module.modulemap
├── Tests/ScreenRecCoreTests/     # Swift Testing
├── Resources/
│   ├── Info.plist                # bundle id, LSMinimumSystemVersion 15.0, NSMicrophoneUsageDescription
│   └── AppIcon.icns
├── scripts/
│   ├── build-app.sh              # build 2 kiến trúc, lipo, dựng .app, ký ad-hoc
│   ├── make-dmg.sh               # tạo .dmg có lối tắt Applications, và .zip
│   └── make-icon.swift           # vẽ biểu tượng app ra PNG rồi iconutil thành .icns
├── install.sh                    # lệnh cài một dòng
├── .github/workflows/release.yml # build và tạo Release khi đẩy tag v*
├── docs/
│   ├── prototype/screenrec-prototype.html
│   └── superpowers/specs/2026-12-16-screenrec-design.md
├── LICENSE                       # MIT cho mã của ScreenRec; LAME giữ LGPL trong Sources/CLame
└── README.md                     # tiếng Việt: cài, cấp quyền, dùng, gỡ lỗi
```

## 8. Đóng gói và phát hành

### 8.1 Build cục bộ (không cần Xcode)

1. `swift build -c release --triple arm64-apple-macosx15.0` và `--triple x86_64-apple-macosx15.0`, rồi `lipo -create` ra binary universal.
2. Dựng `ScreenRec.app/Contents/{MacOS,Resources,Info.plist}`.
3. `codesign --force --sign - --timestamp=none ScreenRec.app` (ad-hoc).
4. `make-dmg.sh`: `hdiutil create` từ thư mục chứa `ScreenRec.app` và symlink `Applications`. Kèm `ScreenRec.zip` (tạo bằng `ditto -c -k --keepParent`) cho lệnh cài.

Bundle id: `io.github.sonvh33.screenrec`. Phiên bản lấy từ tag git.

### 8.2 GitHub Actions

`release.yml` chạy khi đẩy tag `v*` trên runner macOS: chạy `swift test`, `build-app.sh`, `make-dmg.sh`, rồi `gh release create` đính kèm `ScreenRec.dmg` và `ScreenRec.zip`.

### 8.3 Cài trên máy khác

- dmg: tải từ trang Releases, kéo vào Applications. Lần mở đầu macOS chặn vì app chưa notarize, người dùng vào System Settings > Privacy & Security bấm Open Anyway. README có ảnh hướng dẫn.
- Lệnh một dòng:

  ```bash
  curl -fsSL https://raw.githubusercontent.com/sonvh33/screen-recorder/main/install.sh | bash
  ```

  `install.sh` tải `ScreenRec.zip` mới nhất bằng curl (curl không gắn cờ cách ly nên Gatekeeper không chặn), giải nén vào `/Applications` (không có quyền ghi thì vào `~/Applications`), rồi mở app. Tùy chọn `--folder <đường dẫn>` ghi sẵn thư mục lưu vào `Settings` (BR-01). Có thêm `--uninstall`.

### 8.4 Hạn chế đã biết

- Mỗi bản cập nhật có chữ ký ad-hoc khác nhau nên macOS hỏi lại quyền ghi màn hình (BR-02). Ghi rõ trong README.
- macOS 15 trở lên định kỳ hỏi lại người dùng có cho app tiếp tục ghi màn hình không. Đây là hành vi của hệ điều hành, app không tắt được.
- Chế độ Một cửa sổ (`SCContentFilter(desktopIndependentWindow:)`) chỉ nhận âm thanh của app sở hữu cửa sổ; âm thanh của app khác bị câm (đo RMS 0,0 so với khoảng 0,1 khi lọc theo màn hình). Người dùng chọn giữ hành vi này và ghi rõ trên giao diện (`Msg.windowAudioNote`) và README (R26).

## 9. Kiểm thử

### 9.1 Tự động (`swift test`, Swift Testing)

| Đối tượng | Kiểm tra |
|---|---|
| `TimelineMapper` | Tạm dừng một lần, nhiều lần, tạm dừng ngay sau khi bắt đầu; tắt mic thành im lặng; lấp khoảng trống trên 100 ms; độ lệch giống nhau cho mọi track. |
| `OutputPlan` | Tên file theo giờ bắt đầu; hậu tố mp3; trùng tên thêm `(2)`, `(3)`; mp3 tắt; không mic chỉ có mp3 hệ thống. |
| `DiskMonitor` (phần tính toán) | Ước tính số giờ theo mức chất lượng; ngưỡng 2 GB và 500 MB. |
| `Settings` | Giá trị mặc định; lưu và đọc lại; `saveFolder` do lệnh cài ghi sẵn. |
| `LameEncoder` | Mã hóa 3 giây sóng sin 440 Hz, đọc lại bằng `AVAudioFile`, kiểm tra độ dài lệch dưới 50 ms và sample rate 48 kHz. |
| `Finalizer` (tích hợp) | Tạo file `.mov` mẫu có 1 track hình tổng hợp và 2 track tiếng (sin 440 Hz và 880 Hz), chạy Finalizer: mp4 có đúng 1 track hình, 1 track tiếng AAC chứa cả hai tần số; 3 mp3 đúng độ dài; file trung gian bị cắt ngang vẫn khôi phục được. |
| `AppModel` | Thứ tự kiểm tra BR-04 và câu thông báo đúng chữ, dùng bản giả của `Permissions`, `DiskMonitor`, `CaptureEngine`. |

### 9.2 Thủ công, sau đó chạy /qa

Checklist: tiếng hệ thống (phát YouTube), mic (nói), cả hai cùng lúc trong cuộc gọi Meet; tạm dừng 3 lần; tắt mic giữa chừng; ghi một cửa sổ rồi đóng cửa sổ đó; rút AirPods giữa chừng; Nét 60 fps trên màn Retina; ghi 1 giờ và 3 giờ; kill app rồi khôi phục; đĩa dưới 2 GB (dùng ổ ảnh dmg nhỏ làm thư mục lưu); mp4 mở bằng QuickTime, VLC, Chrome, gửi qua iPhone; cài bằng dmg và bằng lệnh trên một Mac khác; chế độ Sáng/Tối, VoiceOver, đi bằng bàn phím.

Sau khi app chạy được, chạy skill /qa với ba lượt UI (so với prototype), UX (luồng đạt mục tiêu), Function (BR-01 đến BR-17).

## 10. Rủi ro và cách xử lý

| # | Rủi ro | Mức | Cách xử lý |
|---|---|---|---|
| R1 | Ghi mic qua ScreenCaptureKit trên macOS 15 có lỗi hoặc giới hạn chưa biết (độ trễ, micro Bluetooth). | Cao | Làm spike đầu tiên trong plan: ghi 1 phút có mic, đo lệch tiếng. Phương án dự phòng: ghi mic bằng `AVCaptureSession` riêng, cùng đồng hồ host time. |
| R2 | ScreenCaptureKit không gửi buffer tiếng hệ thống khi máy im lặng. | Trung bình | `TimelineMapper` đã lấp im lặng; test bằng spike. |
| R3 | LAME khó build thành C target trong SwiftPM (config.h, file asm). | Trung bình | Chỉ lấy phần `libmp3lame` thuần C, tự viết `config.h`, tắt asm. Spike sớm. |
| R4 | Bản trộn bị vỡ tiếng khi cả hai bên cùng to. | Thấp | Bắt đầu với âm lượng 1.0 mỗi track, đo đỉnh trong QA; nếu vỡ thì giảm còn 0.8 hoặc thêm limiter. |
| R5 | Build universal bằng Command Line Tools gặp lỗi với `--triple x86_64`. | Thấp | Kiểm tra ở bước đầu; dự phòng là chỉ build trên GitHub Actions (runner có Xcode). |
| R6 | Đĩa máy dev chỉ còn khoảng 16 GB, test ghi 3 giờ ở mức Nét không đủ chỗ. | Thấp | Test 3 giờ ở mức Tiêu chuẩn, Nét chỉ test 30 phút. |
| R7 | Gatekeeper các bản macOS mới đổi cách cho phép app chưa notarize. | Thấp | README hướng dẫn cả Open Anyway lẫn lệnh cài bằng curl. |
