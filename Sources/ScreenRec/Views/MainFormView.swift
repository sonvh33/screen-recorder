import ScreenRecCore
import SwiftUI

struct MainFormView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            if let notice = model.notice { NoticeBanner(text: notice) { model.notice = nil } }

            VStack(spacing: 16) {
            // Badge 9, 10, 11
            GroupedSection(title: "Nguồn ghi", footer: nil) {
                Picker("Ghi gì", selection: $model.sourceKind) {
                    Label(SourceKind.display.title, systemImage: "display").tag(SourceKind.display)
                    Label(SourceKind.window.title, systemImage: "macwindow").tag(SourceKind.window)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if model.showDisplayPicker {
                    Picker("Màn hình", selection: $model.selectedDisplayID) {
                        ForEach(model.displays) { d in Text(d.label).tag(Optional(d.id)) }
                    }
                }
                if model.sourceKind == .window { WindowPicker(model: model) }
            }

            // Badge 12, 13
            GroupedSection(title: "Hình") {
                HStack(spacing: 10) {
                    ForEach(Quality.allCases, id: \.self) { q in
                        QualityCard(quality: q, selected: model.quality == q) { model.quality = q }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Toggle(isOn: $model.showsCursor) { Label("Hiện con trỏ chuột", systemImage: "cursorarrow") }
                    .toggleStyle(.switch)
            }

            // Badge 14, 15, 16
            GroupedSection(title: "Âm thanh") {
                HStack {
                    Label("Âm thanh hệ thống", systemImage: "speaker.wave.2")
                    Spacer()
                    Text("Luôn ghi").foregroundStyle(Color.srSecondaryText)
                }
                if model.sourceKind == .window {
                    Text(Msg.windowAudioNote).font(.caption).foregroundStyle(Color.srSecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle(isOn: Binding(get: { model.micSwitchOn }, set: { on in Task { await model.setMicEnabled(on) } })) {
                    Label("Ghi tiếng mic", systemImage: "mic")
                }
                .toggleStyle(.switch)
                .disabled(!model.micToggleEnabled)
                if model.micPermission == .denied {
                    Button(Msg.micPermissionMissing) { model.openMicSettings() }
                        .buttonStyle(.srLink)
                        .font(.caption)
                }
                if model.micSwitchOn {
                    Picker("Micro", selection: $model.selectedMicID) {
                        ForEach(model.mics) { m in Text(m.label).tag(Optional(m.id)) }
                    }
                    .padding(.leading, 24)
                }
                Toggle(isOn: $model.exportMp3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Xuất thêm file mp3")
                        Text("Tiếng trộn, tiếng hệ thống, tiếng mic").font(.caption).foregroundStyle(Color.srSecondaryText)
                    }
                }
                .toggleStyle(.switch)
            }

            // Badge 17, 18, 19
            GroupedSection(title: "Lưu vào") {
                HStack {
                    Image(systemName: "folder").foregroundStyle(Color.srSecondaryText).accessibilityHidden(true)
                    PathLink(url: model.saveFolder) { model.openSaveFolder() }
                    Spacer()
                    Button("Đổi…") {
                        if let url = FolderPicker.pick(startingAt: model.saveFolder) { model.chooseFolder(url) }
                    }
                }
                if let error = model.folderError { ErrorLine(error) }
            }
            if let line = model.diskLine {
                Text(line)
                    .font(.caption)
                    .foregroundStyle(model.diskWarning ? Color.srWarning : Color.srSecondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)
            }

            }
            .disabled(model.phase == .starting)

            // Badge 20
            Button { Task { await model.startTapped() } } label: {
                HStack(spacing: 8) {
                    if model.phase == .starting {
                        ProgressView().controlSize(.small)
                    } else {
                        Circle().fill(.white).frame(width: 10, height: 10).accessibilityHidden(true)
                    }
                    Text("Bắt đầu ghi")
                    Text("↩").opacity(0.7).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.srStopButton)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.phase == .starting)
        }
        .padding(20)
    }
}

private struct QualityCard: View {
    let quality: Quality
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(quality.title).font(.headline)
                Text(quality.detail).font(.caption).foregroundStyle(Color.srSecondaryText).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.12) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct NoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.srWarning).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .accessibilityLabel("Đóng thông báo")
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.srWarning.opacity(0.12)))
    }
}
