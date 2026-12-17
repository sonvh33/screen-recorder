import Foundation

/// Mọi câu chữ giao diện. Câu có mã BR phải giữ đúng từng chữ prototype.
public enum Msg {
    public static let folderNotWritable = "Không ghi được vào thư mục này. Chọn thư mục khác." // BR-01
    public static let noMatchingWindow = "Không có cửa sổ phù hợp."
    public static let micPermissionMissing = "Chưa có quyền dùng micro. Bấm để mở System Settings." // BR-03
    public static let pickWindow = "Chọn cửa sổ cần ghi." // BR-05
    public static let tooShort = "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu." // BR-12
    /// I2: ổ đĩa không đủ chỗ cho các file sẽ tạo, nên chưa chạy bước tạo file.
    public static let finalizeNoSpace =
        "Ổ đĩa không đủ chỗ để tạo file. Bản ghi gốc vẫn được giữ, giải phóng dung lượng rồi mở lại ScreenRec để thử lại."
    public static let finalizeFailed = "Không tạo được file mp4. Bản ghi gốc vẫn được giữ, mở lại ScreenRec để thử lại." // BR-16
    /// Câu mới, prototype chưa có: stream không khởi động được vì lý do khác thiếu quyền hoặc mất nguồn.
    public static let startFailed = "Không bắt đầu ghi được. Thử lại hoặc mở lại ScreenRec."

    // BR-13
    public static let windowClosed = "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi."
    public static let displayGone = "Màn hình đang ghi đã bị ngắt nên ScreenRec đã dừng và lưu phần đã ghi."
    public static let micLost = "Micro vừa bị ngắt. Video vẫn đang ghi, tiếng mic từ lúc này sẽ im lặng."
    public static let diskFull = "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi."
    /// M2: stream hoặc writer hỏng giữa chừng vì lý do khác.
    public static let recordingInterrupted = "Ghi bị gián đoạn nên ScreenRec đã dừng và lưu phần đã ghi."

    public static let micRecording = "Mic: đang thu tiếng"
    public static let micMuted = "Mic: đã tắt tiếng"
    public static let micLostStatus = "Mic: đã ngắt"
    public static let micNotRecording = "Mic: không ghi lần này"
    /// I6 (R26): bộ lọc một cửa sổ của ScreenCaptureKit chỉ cho tiếng của app sở hữu cửa sổ đó.
    public static let windowAudioNote = "Chỉ ghi âm thanh của app sở hữu cửa sổ này. Muốn ghi cả âm thanh của app khác, hãy chọn Toàn màn hình."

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
