import SwiftUI

/// 锁屏圆形：最紧迫窗口的环形进度，纯余额账号退回金额文本。
struct AccessoryCircularQuotaWidgetView: View {
    let snapshot: WidgetSnapshot
    let now: Date

    private var account: WidgetAccountSnapshot? {
        snapshot.mostUrgentAccount
    }

    var body: some View {
        if let account, let window = account.worstWindow, let used = window.usedPercent {
            let formatter = QuotaDisplayFormatter(mode: snapshot.effectiveDisplayMode)
            Gauge(value: min(max(formatter.fillPercent(forUsed: used), 0), 100), in: 0...100) {
                Image(systemName: account.provider.symbolName)
            } currentValueLabel: {
                Text(Format.percent(formatter.displayPercent(forUsed: used)))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel(account.accessibilityDescription(now: now, mode: snapshot.effectiveDisplayMode))
        } else if let account, let balance = account.balance {
            VStack(spacing: 0) {
                Text(Format.money(balance.amount, currency: balance.currency))
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(String(localized: "余额"))
                    .font(.system(size: 8))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(account.accessibilityDescription(now: now, mode: snapshot.effectiveDisplayMode))
        } else {
            WidgetUnavailableView(compact: true)
        }
    }
}
