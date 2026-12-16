import AppKit
import ScreenRecCore
import SwiftUI

extension Color {
    /// Màu đã đo tương phản ở prototype (từ 4,5:1 trên nền sáng và tối).
    static let srRed = adaptive(light: NSColor(srgbRed: 0xD1 / 255, green: 0x2F / 255, blue: 0x33 / 255, alpha: 1),
                                dark: NSColor(srgbRed: 1, green: 0x5A / 255, blue: 0x52 / 255, alpha: 1))
    static let srSuccess = adaptive(light: NSColor(srgbRed: 0x1D / 255, green: 0x75 / 255, blue: 0x33 / 255, alpha: 1),
                                    dark: .systemGreen)
    static let srWarning = adaptive(light: NSColor(srgbRed: 0x9A / 255, green: 0x5A / 255, blue: 0, alpha: 1),
                                    dark: .systemOrange)
    static let srStopButton = adaptive(light: NSColor(srgbRed: 0xD1 / 255, green: 0x2F / 255, blue: 0x33 / 255, alpha: 1),
                                       dark: NSColor(srgbRed: 0xC4 / 255, green: 0x34 / 255, blue: 0x2F / 255, alpha: 1))

    /// Chữ phụ: --w-label2 của prototype (#6e6e73 sáng, #a1a1a6 tối), đo 5,07:1 và 5,42:1.
    static let srSecondaryText = adaptive(light: NSColor(srgbRed: 0x6E / 255, green: 0x6E / 255, blue: 0x73 / 255, alpha: 1),
                                          dark: NSColor(srgbRed: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA6 / 255, alpha: 1))

    /// Liên kết (NFR-07): --w-btn-accent của prototype (#0063d1, đo 5,67:1 trên nền sáng), nền tối dùng màu liên kết của hệ thống.
    static let srLink = adaptive(light: NSColor(srgbRed: 0, green: 0x63 / 255, blue: 0xD1 / 255, alpha: 1), dark: .linkColor)

    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
}

/// Nhóm có tiêu đề như form của System Settings.
struct GroupedSection<Content: View>: View {
    let title: String?
    var systemImage: String? = nil
    var footer: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                HStack(spacing: 6) {
                    if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                    Text(title)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 4)
                .accessibilityElement(children: .combine)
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

/// Nút dạng liên kết với màu srLink đủ tương phản (M11). Kiểu .link của hệ thống dùng màu nhấn mặc định, nhạt hơn trên nền sáng.
struct SRLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.srLink)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            .accessibilityAddTraits(.isLink)
    }
}

extension ButtonStyle where Self == SRLinkButtonStyle {
    static var srLink: SRLinkButtonStyle { SRLinkButtonStyle() }
}

/// Đường dẫn rút gọn ~, cắt giữa, rê chuột hiện đầy đủ.
struct PathLink: View {
    let url: URL
    var action: (() -> Void)? = nil

    var body: some View {
        let text = Text(Format.displayPath(url)).lineLimit(1).truncationMode(.middle)
        Group {
            if let action {
                Button(action: action) { text }.buttonStyle(.srLink)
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
