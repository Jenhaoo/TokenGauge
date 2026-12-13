import SwiftUI

/// 矩形复杂功能：账号名、最紧迫窗口、百分比与重置倒计时。
struct AccessoryRectangularQuotaView: View {
    let account: WidgetAccountSnapshot
    let displayMode: QuotaDisplayMode
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: account.provider.symbolName)
                    .font(.caption2)
                Text(account.name)
                    .font(.headline)
                    .lineLimit(1)
            }
            if let window = account.worstWindow {
                HStack(spacing: 4) {
                    Text(window.displayTitle)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(QuotaDisplayFormatter(mode: displayMode).percentText(forUsed: window.usedPercent))
                        .font(.system(.body, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(account.urgencyColor)
                }
                .font(.caption2)
                if let countdown = account.countdownText(now: now) {
                    Text(countdown)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if let balance = account.balance {
                Text(Format.money(balance.amount, currency: balance.currency))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(account.accessibilityDescription(now: now, mode: displayMode))
    }
}
