# Kiểm thử thủ công ScreenRec v1.0.0

Bản kiểm: `build/ScreenRec.app` dựng từ nhánh `feat/screenrec-v1` bằng `scripts/build-app.sh` (release, universal, ký ad-hoc). Máy kiểm: macOS 26.5 (25F71), Apple M1, màn Retina 2560x1600 và màn ngoài 2560x1440.

Thứ tự đã sắp lại theo review cuối: mấy mục dễ hỏng nhất (rút mic, âm thanh ở chế độ cửa sổ, màn hình tĩnh lâu rồi sập app, màn hình ngủ hoặc khóa) làm trước.

Kết quả: Đạt, Không đạt, hoặc Chờ (chưa làm được, ghi lý do).

Ngày 2026-12-17 người dùng quyết định phát hành v1.0.0 trước khi làm checklist này. Lỗi tìm được khi kiểm sẽ sửa trong bản 1.0.x.

| # | Mục kiểm | Cách kiểm | Kỳ vọng | Kết quả | Ghi chú |
|---|---|---|---|---|---|
| 7 | Rút mic | Ghi bằng mic AirPods (hoặc mic USB), cất AirPods vào hộp (rút mic) | Ghi tiếp, toast BR-13 câu 3, công tắc mic khóa, nhãn "Mic: đã ngắt" | Chờ | |
| W | Âm thanh ở chế độ cửa sổ | Ghi cửa sổ Safari đang phát YouTube, đồng thời phát nhạc ở Music | Có dòng phụ về giới hạn âm thanh; file có tiếng YouTube, không có tiếng Music (R26) | Chờ | |
| S | Màn hình tĩnh lâu rồi sập app | Ghi 10 phút không đụng vào màn hình (có tiếng hệ thống), đổi hình ở phút 10, rồi `kill -9` | Hộp thoại khôi phục; file khôi phục có hình đổi ở phút 10 và tiếng đủ, mất tối đa 10 giây cuối | Chờ | |
| L | Màn hình ngủ, khóa máy | Đang ghi thì khóa máy (Ctrl+Cmd+Q) 1 phút, mở lại; rồi để màn hình tự ngủ | Ghi không bị dừng, hoặc dừng và lưu với toast rõ ràng; file mở được | Chờ | |
| 1 | Tiếng hệ thống | Phát YouTube, ghi 1 phút | mp4 và tieng-he-thong.mp3 có tiếng YouTube | Chờ | |
| 2 | Tiếng mic | Nói vào mic, ghi 1 phút | tieng-mic.mp3 có tiếng mình, mp4 có cả hai | Chờ | |
| 3 | Họp thật | Gọi Google Meet 10 phút với một người khác | Nghe rõ cả hai bên trong mp4 | Chờ | |
| 4 | Tạm dừng | Tạm dừng 3 lần trong 2 phút | Video liền mạch, đồng hồ khớp độ dài file | Chờ | |
| 5 | Tắt mic giữa chừng | Tắt mic 20 giây | Đoạn đó tieng-mic.mp3 im lặng, mp4 chỉ còn tiếng máy | Chờ | |
| 6 | Ghi cửa sổ rồi đóng | Ghi TextEdit, đóng cửa sổ | Toast BR-13 câu 1, file được lưu | Chờ | |
| 8 | Nét 60 fps | Ghi 1 phút mức Nét trên màn Retina | Video độ phân giải gốc (cạnh dài tối đa 3840), 60 fps | Chờ | |
| 9 | Ghi 1 giờ | Tiêu chuẩn, 1 giờ | Tạo file dưới 3 phút (NFR-06), cỡ file khoảng 1,2 GB (NFR-04) | Chờ | |
| 10 | Ghi 3 giờ | Tiêu chuẩn, 3 giờ | Vỗ tay ở phút cuối: tiếng và hình lệch dưới 100 ms (NFR-02) | Chờ | |
| 11 | CPU | Activity Monitor trong 10 phút ghi Tiêu chuẩn | Trung bình dưới 15% (NFR-03) | Chờ | |
| 12 | Sập app | `kill -9` tiến trình ScreenRec khi đang ghi 2 phút, mở lại | Hộp thoại khôi phục, file khôi phục mất tối đa 10 giây cuối (NFR-05) | Chờ | |
| 13 | Đĩa dưới 2 GB | Ổ ảo 1,5 GB (`hdiutil create -size 1.5g -fs APFS -volname Nho`), chọn `/Volumes/Nho` làm thư mục lưu | Hộp thoại "Ổ đĩa sắp đầy"; ghi tiếp tới ngưỡng thì tự dừng với toast BR-13 câu 4 | Chờ | |
| 14 | Trình phát | Mở mp4 bằng QuickTime, VLC, Chrome, gửi AirDrop sang iPhone | Đều phát được và có tiếng | Chờ | |
| 15 | Sáng/Tối | Đổi giao diện macOS | Mọi màn đọc rõ | Chờ | |
| 16 | VoiceOver, bàn phím | Bật VoiceOver (Cmd+F5), đi bằng Tab | Đọc đúng nhãn, Return kích hoạt nút chính | Chờ | |
| 17 | Cài trên Mac khác | Cài bằng dmg và bằng lệnh curl trên một Mac khác | Mở được, cấp quyền xong ghi được ngay | Chờ | Cần máy khác, làm sau khi phát hành |

## Lỗi tìm thấy

Chưa có.
