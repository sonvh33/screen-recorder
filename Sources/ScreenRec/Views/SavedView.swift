import ScreenRecCore
import SwiftUI

struct SavedView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let result = model.saved {
                // Badge 26
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Color.srSuccess).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đã lưu bản ghi").font(.headline)
                        Text(result.subtitle).font(.callout).foregroundStyle(Color.srSecondaryText)
                            .lineLimit(1).truncationMode(.middle).help(result.folder.path)
                    }
                }
                // Badge 27
                GroupedSection(title: nil) {
                    ForEach(result.files, id: \.url) { file in
                        Button { model.open(file) } label: {
                            HStack(spacing: 8) {
                                Text(file.kind.badge)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15)))
                                Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(Format.fileSize(file.bytes)).foregroundStyle(Color.srSecondaryText).monospacedDigit()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(file.url.path)
                    }
                }
                // Badge 28, 29
                HStack {
                    Button("Hiện trong Finder") { model.revealSaved() }
                    Spacer()
                    Button("Ghi bản mới") { model.newRecording() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
    }
}
