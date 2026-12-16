import ScreenRecCore
import SwiftUI

struct ProcessingView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đang tạo file…").font(.title3.weight(.semibold))
            if let status = model.finalize {
                let fraction = status.fraction.isNaN ? 0 : min(max(status.fraction, 0), 1)
                Text(Msg.processingSubtitle(duration: status.duration)).foregroundStyle(Color.srSecondaryText)
                ProgressView(value: fraction) {
                    HStack {
                        Text(status.currentTitle)
                        Spacer()
                        Text("\(Int(fraction * 100))%").monospacedDigit()
                    }
                    .font(.callout)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(status.steps.enumerated()), id: \.offset) { index, kind in
                        HStack(spacing: 8) {
                            StepIcon(state: index < status.index ? .done : (index == status.index ? .active : .waiting))
                            Text(kind.stepTitle).foregroundStyle(index <= status.index ? Color.primary : Color.srSecondaryText)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(index < status.index ? "xong" : (index == status.index ? "đang làm" : "chờ"))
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
