import AppKit
import ScreenRecCore
import SwiftUI

struct WindowPicker: View {
    @Bindable var model: AppModel
    @State private var open = false
    @State private var query = ""
    @FocusState private var filterFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                query = ""
                open = true
                Task { await model.refreshWindows() }
            } label: {
                HStack {
                    Text(model.selectedWindow?.label ?? "Gõ tên app hoặc tiêu đề cửa sổ")
                        .foregroundStyle(model.selectedWindow == nil ? Color.srSecondaryText : Color.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Color.srSecondaryText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(model.windowError == nil ? Color(nsColor: .separatorColor) : Color.srRed,
                                  lineWidth: model.windowError == nil ? 1 : 2))
            }
            .buttonStyle(.plain)
            .help(model.selectedWindow?.label ?? "")
            .accessibilityLabel("Cửa sổ")
            .accessibilityValue(model.selectedWindow?.label ?? "Chưa chọn")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(spacing: 0) {
                    TextField("Lọc cửa sổ…", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .focused($filterFocused)
                        .onSubmit {
                            if let first = filtered.first {
                                model.selectWindow(first)
                                open = false
                            }
                        }
                        .padding(8)
                    if filtered.isEmpty {
                        Text(Msg.noMatchingWindow)
                            .foregroundStyle(Color.srSecondaryText)
                            .frame(width: 360, height: 260)
                    } else {
                    List(filtered) { item in
                        Button {
                            model.selectWindow(item)
                            open = false
                        } label: {
                            HStack(spacing: 8) {
                                AppIcon(bundleID: item.bundleID)
                                Text(item.label).lineLimit(1).truncationMode(.tail)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 360, height: 260)
                    }
                }
                .onAppear { filterFocused = true }
            }
            if let error = model.windowError { ErrorLine(error) }
        }
    }

    private var filtered: [WindowItem] { model.windows.filter { WindowFilter.matches($0, query: query) } }
}

private struct AppIcon: View {
    let bundleID: String?

    var body: some View {
        Group {
            if let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "macwindow").resizable().scaledToFit().foregroundStyle(Color.srSecondaryText)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}
