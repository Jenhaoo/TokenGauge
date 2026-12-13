import SwiftUI
import WidgetKit

/// 灵动岛：compact 显示图标与百分比，expanded 显示账号、窗口、剩余与倒计时，minimal 只显示图标。
struct QuotaLiveActivityDynamicIsland {
    let context: ActivityViewContext<QuotaLiveActivityAttributes>

    private var attributes: QuotaLiveActivityAttributes { context.attributes }
    private var state: QuotaLiveActivityAttributes.ContentState { context.state }
    private var formatter: QuotaDisplayFormatter { QuotaDisplayFormatter(mode: attributes.displayMode) }

    var body: DynamicIsland {
        DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                HStack(spacing: 5) {
                    Image(systemName: attributes.provider.symbolName)
                        .foregroundStyle(Theme.providerTint(attributes.provider))
                    Text(attributes.accountName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }

            DynamicIslandExpandedRegion(.trailing) {
                Text(formatter.percentText(forUsed: state.usedPercent))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.urgencyColor(state.usedPercent))
                    .monospacedDigit()
                    .lineLimit(1)
            }

            DynamicIslandExpandedRegion(.center) {
                Text(attributes.displayWindowTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            DynamicIslandExpandedRegion(.bottom) {
                HStack(spacing: 12) {
                    Label {
                        countdown
                    } icon: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Spacer(minLength: 4)

                    Text(String(localized: "更新于 \(Format.relative(state.refreshedAt))"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        } compactLeading: {
            Image(systemName: attributes.provider.symbolName)
                .foregroundStyle(Theme.providerTint(attributes.provider))
        } compactTrailing: {
            // Duo 外屏等窄竖胶囊只有约 37pt 宽：完整文案放不下时依次退化为纯百分比、图标。
            ViewThatFits(in: .horizontal) {
                Text(formatter.compactPercentText(forUsed: state.usedPercent))
                Text(formatter.barePercentText(forUsed: state.usedPercent))
                Image(systemName: attributes.provider.symbolName)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.urgencyColor(state.usedPercent))
            .monospacedDigit()
            .lineLimit(1)
        } minimal: {
            Image(systemName: attributes.provider.symbolName)
                .foregroundStyle(Theme.urgencyColor(state.usedPercent))
        }
        .keylineTint(Theme.urgencyColor(state.usedPercent))
    }

    @ViewBuilder
    private var countdown: some View {
        if let resetAt = attributes.resetAt, resetAt > .now {
            Text(timerInterval: Date.now...resetAt, countsDown: true)
                .monospacedDigit()
        } else {
            Text(String(localized: "即将重置"))
        }
    }
}
