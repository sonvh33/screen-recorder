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

Lệnh gỡ xóa app, cài đặt và quyền của app (Screen Recording, Microphone). Các bản ghi trong thư mục lưu được giữ nguyên.

## Hạn chế đã biết

- Mỗi lần cập nhật, macOS có thể hỏi lại quyền ghi màn hình, vì app ký ad-hoc nên mỗi bản có chữ ký khác nhau.
- Sau khi cập nhật, nếu System Settings vẫn hiện ScreenRec đang bật mà app báo không có quyền ghi màn hình, hãy tắt công tắc của ScreenRec rồi bật lại.
- macOS định kỳ hỏi lại có cho ScreenRec tiếp tục ghi màn hình không. Đây là hành vi của hệ điều hành.
- Chế độ Một cửa sổ chỉ ghi âm thanh của app có cửa sổ đó. Muốn ghi cả âm thanh của app khác (ví dụ nhạc nền, cuộc gọi), hãy chọn Toàn màn hình.
- Phím Tab chỉ đi qua mọi nút khi bật Keyboard navigation trong System Settings > Keyboard.

## Build từ mã nguồn

Cần Swift 6 (Command Line Tools hoặc Xcode) trên macOS 15 trở lên.

```bash
scripts/test.sh          # chạy test
scripts/build-app.sh     # build/ScreenRec.app, universal, ký ad-hoc
scripts/make-dmg.sh      # build/ScreenRec.dmg và build/ScreenRec.zip
```

Khi phát triển, mỗi lần build lại bản ký ad-hoc có thể phải cấp lại quyền Screen Recording. Đặt lại quyền bằng lệnh:

```bash
tccutil reset ScreenCapture io.github.sonvh33.screenrec
```

## Giấy phép

Mã của ScreenRec theo giấy phép MIT. Thư mục `Sources/CLame` chứa LAME 3.100 theo giấy phép LGPL 2.
