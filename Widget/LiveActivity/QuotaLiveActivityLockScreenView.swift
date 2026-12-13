import SwiftUI
import WidgetKit

/// 锁屏实时活动：账号 + 窗口、按显示口径的百分比、重置倒计时。
/// 设备未解锁时系统按隐私原因重绘，账号名与具体数字替换为通用占位；
/// 敏感文本同时标记 `privacySensitive`，由系统在锁屏状态模糊。
struct QuotaLiveActivityLockScreenView: View {
    let context: ActivityViewContext<QuotaLiveActivityAttributes>

    @Environment(\.redactionReasons) private var redactionReasons

    private var attributes: QuotaLiveActivityAttributes { context.attributes }
    private var state: QuotaLiveActivityAttributes.ContentState { context.state }
    private var formatter: QuotaDisplayFormatter { QuotaDisplayFormatter(mode: attributes.displayMode) }
    private var isPrivate: Bool { redactionReasons.contains(.privacy) }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: attributes.provider.symbolName)
                        .foregroundStyle(Theme.providerTint(attributes.provider))
                    if isPrivate {
                        Text(verbatim: "TokenGauge")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    } else {
                        Text(attributes.accountName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }

                if isPrivate {
                    Text(String(localized: "解锁后查看额度"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(attributes.displayWindowTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .privacySensitive()
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if isPrivate {
                        Text(verbatim: "•••")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(formatter.percentText(forUsed: state.usedPercent))
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.urgencyColor(state.usedPercent))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 5) {
                Text(String(localized: "重置倒计时"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if isPrivate {
                    Text(verbatim: "•••")
                        .font(.callout.weight(.semibold))
                } else {
                    countdown
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                    Text(String(localized: "更新于 \(Format.relative(state.refreshedAt))"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .privacySensitive()
                }
            }
        }
        .padding(16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if isPrivate {
            return String(localized: "额度实时活动，解锁后查看")
        }
        return String(
            localized: "\(attributes.accountName) \(attributes.displayWindowTitle)，\(formatter.accessibilityText(forUsed: state.usedPercent))，\(Format.countdown(until: attributes.resetAt))"
        )
    }

    @ViewBuilder
    private var countdown: some View {
        if let resetAt = attributes.resetAt, resetAt > .now {
            Text(timerInterval: Date.now...resetAt, countsDown: true)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } else {
            Text(String(localized: "即将重置"))
        }
    }
}
