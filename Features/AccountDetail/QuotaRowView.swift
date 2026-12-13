import SwiftUI

/// 详情页额度窗口的紧凑行：标签 + 细进度条 + 百分比 + 重置倒计时。
struct QuotaRowView: View {
    let window: QuotaWindow
    let mode: QuotaDisplayMode

    private var formatter: QuotaDisplayFormatter {
        QuotaDisplayFormatter(mode: mode)
    }

    private var color: Color {
        formatter.urgencyColor(forUsed: window.usedPercent)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(window.displayTitle)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(window.isOverLimit ? Color.red : Color.primary)
                .frame(width: 96, alignment: .leading)

            QuotaBarView(
                fillPercent: formatter.fillPercent(forUsed: window.clampedUsed),
                color: color,
                height: 6
            )
            .frame(maxWidth: .infinity)

            Text(formatter.percentText(forUsed: window.usedPercent))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 58, alignment: .trailing)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Format.shortCountdown(until: window.resetAt, now: context.date))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 62, alignment: .trailing)
            }
        }
    }
}
