import ScreenRecCore
import SwiftUI

struct ProcessingView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đang tạo file…").font(.title3.weight(.semibold))
            if let status = model.finalize {
                Text(Msg.processingSubtitle(duration: status.duration)).foregroundStyle(.secondary)
                ProgressView(value: status.overall) {
                    HStack {
                        Text(status.currentTitle)
                        Spacer()
                        Text("\(Int(status.fraction * 100))%").monospacedDigit()
                    }
                    .font(.callout)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(status.steps.enumerated()), id: \.offset) { index, kind in
                        HStack(spacing: 8) {
                            StepIcon(state: index < status.index ? .done : (index == status.index ? .active : .waiting))
                            Text(kind.stepTitle).foregroundStyle(index <= status.index ? .primary : .secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }
}

private struct StepIcon: View {
    enum StepState { case done, active, waiting }
    let state: StepState

    var body: some View {
        Group {
            switch state {
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.srSuccess)
            case .active: ProgressView().controlSize(.small)
            case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
