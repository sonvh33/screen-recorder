# Spike ghi mic và tiếng hệ thống bằng ScreenCaptureKit (R1, R2)

Ngày chạy: 2026-12-16. Máy: macOS 26.5 (Darwin 25.5.0), arm64, Swift 6.3.2. Script: `spikes/capture-spike.swift`, chạy `swift spikes/capture-spike.swift 30`.

## Cách chạy

Không có người thao tác, nên tự sinh tiếng hệ thống: sau 8 giây chạy `say "Xin chào, đây là bài kiểm tra âm thanh hệ thống"`, rồi `afplay` Glass.aiff và Ping.aiff. Từ đó tới giây 30 máy im lặng. Quyền ghi màn hình và micro đã được user cấp cho app chạy lệnh.

## Output đầy đủ

```
mic permission: true
mic device: BlackHole 2ch
Đang ghi 30 giây: phát YouTube 10 giây, nói vào mic 10 giây, rồi để máy im lặng tới hết.
first screen t=0.199 lag=0.008
first audio t=0.216 lag=0.136
format audio: sr=48000.0 ch=2 bits=32 float=true interleaved=false frames=960
first mic t=0.498 lag=0.016
format mic: sr=48000.0 ch=2 bits=32 float=true interleaved=true frames=512
screen: count=920 first=0.199 last=31.550 maxGap=0.050
audio: count=1567 first=0.216 last=31.536 maxGap=0.020
mic: count=2914 first=0.498 last=31.570 maxGap=0.011
```

## Kết quả (lần 1, thiết bị vào mặc định là BlackHole 2ch)

| Mục | Giá trị |
|---|---|
| Định dạng `audio` (tiếng hệ thống) | 48000 Hz, 2 kênh, Float32, không xen kẽ (planar), 960 frame mỗi buffer |
| Định dạng `mic` | 48000 Hz, 2 kênh, Float32, xen kẽ (interleaved), 512 frame mỗi buffer |
| Lag của `mic` buffer đầu | 0.016 s (buffer đầu tới ở t=0.498 s) |
| Lag của `audio` buffer đầu | 0.136 s (tới ở t=0.216 s) |
| `audio` maxGap | 0.020 s, tính trên cả 30 giây chạy (không tách riêng đoạn im lặng). Đây là cận trên cho mọi khoảng hở trong đoạn im lặng, nên tiếng hệ thống vẫn gửi buffer đều khi máy im lặng |
| `mic` maxGap | 0.011 s |
| `screen` maxGap | 0.050 s |
| `STOPPED` | Không xuất hiện |
| Số buffer | screen 920, audio 1567, mic 2914 |

Ghi chú: `audio` là planar còn `mic` là interleaved, nên `AudioBufferReader.planes` ở Task 9 phải xử lý cả hai bố cục (đọc cờ `kAudioFormatFlagIsNonInterleaved`).

## Hạn chế của lần chạy

- Thiết bị vào mặc định trong lần 1 là `BlackHole 2ch` (thiết bị ảo), không phải micro tích hợp, nên định dạng mic lần 1 (2 kênh) là của thiết bị ảo. Lần 2 ở phần dưới đã chạy lại với micro tích hợp và cho kết quả mono.
- Vì mic là BlackHole nên không kiểm tra được việc mic thu loa phát ra từ `say`. Mục đích đo định dạng, lag và khoảng hở vẫn đạt.
- Không có người đọc nội dung tiếng, chỉ đo metadata buffer.

## Hành vi khi rút micro (hoãn)

Bước rút AirPods không chạy. Theo quyết định của controller, hành vi mic ngắt giữa chừng (có `STOPPED` không, buffer mic có ngừng không, sample rate mic của AirPods) được hoãn sang mục 7 trong checklist thủ công của Task 25. BR-13 vẫn chưa được kiểm chứng ở điểm này.

## Quyết định theo bảng

Kết quả: làm tiếp có điều kiện. Hàng 1 của bảng (mic có buffer, Float32, stream không dừng) đúng với các điều kiện đã thử: mic có buffer (2914 ở lần 1, 2939 ở lần 2), Float32, không có `STOPPED`. Vế còn lại của hàng 1, "stream không dừng khi rút micro", chưa được thử, đang chờ Task 25 mục 7. Không rơi vào hàng "Dừng plan" nào ở các điều kiện đã thử. Mic không phải Int16 nên chưa cần sửa Task 9 cho Int16, chỉ cần đọc được cả planar lẫn interleaved.

Phát hiện của lần 2 so với bảng: micro tích hợp là mono nhưng vẫn là Float32, nên không hàng "không phải Float32" nào áp dụng. Mono được xử lý bằng việc nhân đôi kênh trong `AudioNormalizer` (Task 10, đã cài và có test cho trường hợp mono interleaved), nên không đổi hướng của plan.

## Lần chạy 2: micro tích hợp (MacBook Pro Microphone)

Script được sửa nhẹ: biến môi trường `SPIKE_MIC` chọn thiết bị theo tên (so khớp chuỗi con, không phân biệt hoa thường) và script in danh sách thiết bị vào. Lệnh: `SPIKE_MIC="MacBook" swift spikes/capture-spike.swift 30`, cùng cách sinh tiếng hệ thống như lần 1 (`say` sau 8 giây, rồi Glass và Ping, sau đó im lặng).

```
mic permission: true
input device: Aggregate Device id=~:AMS2_Aggregate:0
input device: BlackHole 2ch id=BlackHole2ch_UID
input device: MacBook Pro Microphone id=BuiltInMicrophoneDevice
input device: Microsoft Teams Audio id=MSLoopbackDriverDevice_UID
mic device: MacBook Pro Microphone
Đang ghi 30 giây: phát YouTube 10 giây, nói vào mic 10 giây, rồi để máy im lặng tới hết.
first screen t=0.095 lag=-0.008
first audio t=0.097 lag=0.043
format audio: sr=48000.0 ch=2 bits=32 float=true interleaved=false frames=960
first mic t=0.197 lag=0.025
format mic: sr=48000.0 ch=1 bits=32 float=true interleaved=true frames=512
screen: count=922 first=0.095 last=31.545 maxGap=0.067
audio: count=1570 first=0.097 last=31.477 maxGap=0.020
mic: count=2939 first=0.197 last=31.527 maxGap=0.011
```

| Mục | Giá trị |
|---|---|
| Định dạng `mic` | 48000 Hz, 1 kênh (mono), Float32, interleaved, 512 frame mỗi buffer |
| Lag của `mic` buffer đầu | 0.025 s (tới ở t=0.197 s) |
| `mic` maxGap | 0.011 s, 2939 buffer |
| `audio` | giống lần 1: 48 kHz, 2 kênh, Float32, planar, maxGap 0.020 s |
| `STOPPED` | Không xuất hiện |

Script chỉ đo metadata buffer, không đo biên độ, nên không khẳng định mic có thu được tiếng `say` hay không.

Kết luận từ lần 2: micro tích hợp ra mono, khác với BlackHole 2ch (stereo). Vì vậy bước chuẩn hóa ở Task 10 phải nhân đôi kênh mic mono thành stereo (đã có trong ràng buộc chung), và `AudioBufferReader.planes` phải đọc đúng số kênh theo từng buffer, không giả định 2 kênh.

## Lưu ý về thiết bị mặc định

Máy của user có thiết bị vào mặc định của macOS là `BlackHole 2ch`. App mặc định dùng micro mặc định của macOS ở ô chọn Micro trong màn chính (badge 15 của prototype), nên với cấu hình lúc chạy app sẽ ghi từ BlackHole chứ không phải micro tích hợp, trừ khi user chọn lại. Sau đó user đã đổi thiết bị vào mặc định của macOS sang MacBook Pro Microphone. Thiết bị khả dụng khi chạy: Aggregate Device, BlackHole 2ch, MacBook Pro Microphone, Microsoft Teams Audio.
