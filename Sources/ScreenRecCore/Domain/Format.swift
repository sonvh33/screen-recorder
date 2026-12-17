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
