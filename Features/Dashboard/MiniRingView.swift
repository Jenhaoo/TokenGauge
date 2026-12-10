import SwiftUI

struct MiniRingView: View {
    let percent: Double?
    let color: Color
    var hasIssue: Bool = false
    var size: CGFloat = 38
    var centerText: String? = nil

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.10), lineWidth: 4)
            if let percent {
                Circle()
                    .trim(from: 0, to: max(0.02, min(1, percent / 100)))
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if hasIssue {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(.orange)
            } else if let centerText {
                Text(centerText)
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
            } else if let percent {
                Text("\(Int(percent.rounded()))")
                    .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
            } else {
                Text("—")
                    .font(.system(size: size * 0.28, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
