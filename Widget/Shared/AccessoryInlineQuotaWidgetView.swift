import SwiftUI

/// 锁屏单行：最紧迫账号与窗口的一行摘要。
struct AccessoryInlineQuotaWidgetView: View {
    let snapshot: WidgetSnapshot
    let now: Date

    private var account: WidgetAccountSnapshot? {
        snapshot.mostUrgentAccount
    }

    var body: some View {
        if let account, account.worstWindow != nil || account.balance != nil {
            Text(inlineText(account))
                .lineLimit(1)
                .accessibilityLabel(
                    account.accessibilityDescription(now: now, mode: snapshot.effectiveDisplayMode)
                )
        } else {
            WidgetUnavailableView(compact: true)
        }
    }

    private func inlineText(_ account: WidgetAccountSnapshot) -> String {
        let formatter = QuotaDisplayFormatter(mode: snapshot.effectiveDisplayMode)
        if let window = account.worstWindow {
            var text = "\(account.name) \(window.displayTitle) \(formatter.percentText(forUsed: window.usedPercent))"
            if let countdown = account.countdownText(now: now) {
                text += " · \(countdown)"
            }
            return text
        }
        return String(localized: "\(account.name) 余额 \(account.primaryDisplay(mode: snapshot.effectiveDisplayMode))")
    }
}
