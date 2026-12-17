import ScreenRecCore
import SwiftUI

struct RecordingView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paused: Bool { model.phase == .paused }

    var body: some View {
        VStack(spacing: 16) {
            // Badge 21, 22
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    RecDot(paused: paused, animate: !reduceMotion)
                    Text(paused ? "Tạm dừng" : "Đang ghi").font(.headline)
                }
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(Format.hms(model.elapsed(at: context.date)))
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .opacity(paused ? 0.45 : 1)
                        .accessibilityLabel("Thời gian đã ghi \(Format.hms(model.elapsed(at: context.date)))")
                }
                Label(model.recordingInfo, systemImage: model.sourceKind == .window ? "macwindow" : "display")
                    .font(.callout)
                    .foregroundStyle(Color.srSecondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(model.recordingInfo)
            }
            .padding(.top, 8)

            // Badge 14 khi đang ghi
            GroupedSection(title: "Âm thanh") {
                HStack {
                    Label("Âm thanh hệ thống", systemImage: "speaker.wave.2")
                    Spacer()
                    Text("Đang ghi").foregroundStyle(Color.srSecondaryText)
                }
                if model.sourceKind == .window {
                    Text(Msg.windowAudioNote).font(.caption).foregroundStyle(Color.srSecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle(isOn: Binding(get: { model.micSwitchOn }, set: { _ in model.toggleMicMute() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.micStatusTitle)
                        if let name = model.recordingMicName {
                            Text(name).font(.caption).foregroundStyle(Color.srSecondaryText)
                        }
                    }
                }
                .toggleStyle(.switch)
                .disabled(!model.micToggleEnabled)
            }

            // Badge 23, 24
            HStack(spacing: 10) {
                Button { model.togglePause() } label: {
                    Label(paused ? "Tiếp tục" : "Tạm dừng", systemImage: paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                Button { Task { await model.stopAndFinalize() } } label: {
                    Label("Dừng và lưu", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.srStopButton)
                .controlSize(.large)
            }

            Text("Cửa sổ ScreenRec không xuất hiện trong video. Thu nhỏ cửa sổ thì vẫn ghi tiếp.")
                .font(.caption)
                .foregroundStyle(Color.srSecondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }
}

private struct RecDot: View {
    let paused: Bool
    let animate: Bool
    @State private var dim = false

    private var blinking: Bool { animate && !paused }

    var body: some View {
        Circle()
            .fill(paused ? Color.srSecondaryText : Color.srRed)
            .frame(width: 10, height: 10)
            .opacity(dim && blinking ? 0.3 : 1)
            .onAppear { restart() }
            .onChange(of: paused) { restart() }
            .onChange(of: animate) { restart() }
            .accessibilityHidden(true)
    }

    private func restart() {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { dim = false }
        guard blinking else { return }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true }
        }
    }
}
