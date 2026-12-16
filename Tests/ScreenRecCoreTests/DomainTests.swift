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

    /// M3: cạnh dài tối đa 3840, giữ tỉ lệ, cạnh chẵn.
    @Test func highKeepsNativeSizeUpToLongSide3840() {
        let retina = Quality.high.outputSize(sourceWidth: 3024, sourceHeight: 1964)
        #expect(retina.width == 3024 && retina.height == 1964)
        let fiveK = Quality.high.outputSize(sourceWidth: 5120, sourceHeight: 2880)
        #expect(fiveK.width == 3840 && fiveK.height == 2160)
        let portrait = Quality.high.outputSize(sourceWidth: 2880, sourceHeight: 5120)
        #expect(portrait.width == 2160 && portrait.height == 3840)
        let sixK = Quality.high.outputSize(sourceWidth: 6016, sourceHeight: 3384)
        #expect(sixK.width == 3840 && sixK.height == 2160)
        let odd = Quality.high.outputSize(sourceWidth: 4001, sourceHeight: 3001)
        #expect(odd.width == 3840 && odd.height % 2 == 0 && abs(odd.height - 2880) <= 2)
    }

    /// M4: file trung gian phân mảnh mỗi 5 giây.
    @Test func writerFragmentsEveryFiveSeconds() {
        let c = WriterConfig(url: URL(fileURLWithPath: "/tmp/x.mov"), width: 2, height: 2, fps: 30, videoBitrate: 1, hasMic: false)
        #expect(c.fragmentSeconds == 5)
    }

    @Test func oddSizesBecomeEven() {
        let size = Quality.high.outputSize(sourceWidth: 801, sourceHeight: 601)
        #expect(size.width == 800 && size.height == 600)
    }

    @Test func bitrates() {
        #expect(Quality.standard.videoBitrate(width: 1920, height: 1246) == 2_500_000)
        #expect(Quality.high.videoBitrate(width: 3024, height: 1964) == 8_908_704)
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
        #expect(Msg.windowAudioNote == "Chỉ ghi âm thanh của app sở hữu cửa sổ này. Muốn ghi cả âm thanh của app khác, hãy chọn Toàn màn hình.")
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
