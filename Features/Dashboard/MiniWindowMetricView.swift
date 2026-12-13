import SwiftUI

/// 列表行里的单个迷你窗口指标：短标签 + 百分比 + 细条 + 重置倒计时。
struct MiniWindowMetricView: View {
    let window: QuotaWindow
    let now: Date
    let mode: QuotaDisplayMode

    private var formatter: QuotaDisplayFormatter {
        QuotaDisplayFormatter(mode: mode)
    }

    private var color: Color {
        formatter.urgencyColor(forUsed: window.usedPercent)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                Text(Format.windowLabel(window))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(formatter.compactPercentText(forUsed: window.usedPercent))
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }

            QuotaBarView(
                fillPercent: formatter.fillPercent(forUsed: window.clampedUsed),
                color: color,
                height: 4
            )

            Text(Format.shortCountdown(until: window.resetAt, now: now))
                .font(.system(size: 9))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            String(localized: "\(window.displayTitle)，\(formatter.accessibilityText(forUsed: window.usedPercent))，\(Format.countdown(until: window.resetAt))")
        )
    }
}
