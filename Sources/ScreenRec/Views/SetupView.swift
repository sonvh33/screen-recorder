import AppKit
import ScreenRecCore
import SwiftUI

struct SetupView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 18) {
            // Badge 1
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
                Text("Chào mừng đến ScreenRec").font(.title2.weight(.semibold))
                Text("Thiết lập một lần, lần sau mở là ghi được ngay.").foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            // Badge 2, 3
            GroupedSection(title: "Thư mục tự động lưu bản ghi", systemImage: "folder",
                           footer: "Mỗi lần bấm Dừng, file tự lưu vào đây. Đổi được sau trong màn chính.") {
                HStack {
                    PathLink(url: model.saveFolder)
                    Spacer()
                    Button("Chọn thư mục…") { pickFolder() }
                }
                if let error = model.folderError { ErrorLine(error) }
            }

            // Badge 4 đến 7
            GroupedSection(title: "Quyền cần cấp") {
                PermissionRow(title: "Ghi màn hình và âm thanh hệ thống", granted: model.screenGranted,
                              pending: "Chưa cấp · bắt buộc", required: true, buttonLabel: "Cấp quyền ghi màn hình") {
                    model.requestScreenPermission()
                }
                Divider()
                PermissionRow(title: "Micro", granted: model.micPermission == .granted,
                              pending: "Chưa cấp · cần khi ghi tiếng mic", required: false, buttonLabel: "Cấp quyền micro") {
                    Task { await model.requestMicPermission() }
                }
            }

            // Badge 8
            Button { model.finishSetup() } label: {
                Text("Bắt đầu dùng").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(20)
    }

    private func pickFolder() {
        if let url = FolderPicker.pick(startingAt: model.saveFolder) { model.chooseFolder(url) }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let pending: String
    let required: Bool
    let buttonLabel: String
    let request: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(granted ? "Đã cấp" : pending)
                    .font(.caption)
                    .foregroundStyle(granted ? Color.srSuccess : (required ? Color.srWarning : Color.secondary))
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if !granted { Button("Cấp quyền", action: request).accessibilityLabel(buttonLabel) }
        }
    }
}
