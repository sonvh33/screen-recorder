import Foundation

enum Env {
    /// GitHub Actions đặt CI=true. Máy ảo CI không có bộ mã hóa H.264 phần cứng nên tắt các test ghi video.
    static let hasVideoEncoder = ProcessInfo.processInfo.environment["CI"] == nil
}

func approx(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool {
    abs(a - b) <= tolerance
}
