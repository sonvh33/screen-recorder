import ScreenRecCore
import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .launching:
                ProgressView().frame(height: 200)
            case .setup:
                SetupView(model: model)
            case .ready, .starting:
                MainFormView(model: model)
            case .recording, .paused:
                RecordingView(model: model)
            case .finalizing:
                ProcessingView(model: model)
            case .saved:
                SavedView(model: model)
            }
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { ToastView(text: model.toast) }
        .animation(.default, value: model.toast)
    }
}
