import Foundation

public enum Quality: String, Codable, CaseIterable, Sendable {
    case standard, high

    public var title: String { self == .standard ? "Tiêu chuẩn" : "Nét" }
    public var detail: String { self == .standard ? "1080p · 30 fps · nhẹ, hợp họp dài" : "Độ phân giải gốc · 60 fps" }
    public var fps: Int { self == .standard ? 30 : 60 }
    /// Dung lượng trung bình mỗi giờ, dùng cho dòng ước tính ở badge 19 (NFR-04).
    public var bytesPerHour: Double { self == .standard ? 1.2e9 : 4.0e9 }

    /// Mức Nét: cạnh dài tối đa 3840 (M3). Bộ mã hóa H.264 phần cứng không nhận khung lớn hơn (màn 5K, 6K, kể cả dựng dọc).
    public static let maxHighLongSide = 3840
    /// Mức Tiêu chuẩn: rộng tối đa 1920.
    public static let maxStandardWidth = 1920

    public func outputSize(sourceWidth: Int, sourceHeight: Int) -> (width: Int, height: Int) {
        let scale: Double
        switch self {
        case .standard: scale = Double(Self.maxStandardWidth) / Double(max(1, sourceWidth))
        case .high: scale = Double(Self.maxHighLongSide) / Double(max(1, sourceWidth, sourceHeight))
        }
        guard scale < 1 else { return (Self.even(sourceWidth), Self.even(sourceHeight)) }
        return (Self.even(Int((Double(sourceWidth) * scale).rounded())), Self.even(Int((Double(sourceHeight) * scale).rounded())))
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
