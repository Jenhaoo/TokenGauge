import SwiftUI

/// 小组件内容的展示辅助：统一最紧迫窗口、数值与倒计时文案。
extension WidgetAccountSnapshot {
    func primaryDisplay(mode: QuotaDisplayMode) -> String {
        if let window = worstWindow {
            return QuotaDisplayFormatter(mode: mode).percentText(forUsed: window.usedPercent)
        }
        if let balance {
            return Format.money(balance.amount, currency: balance.currency)
        }
        return "—"
    }

    var windowTitleDisplay: String? {
        if let window = worstWindow {
            return window.displayTitle
        }
        return balance == nil ? nil : String(localized: "可用余额")
    }

    var urgencyColor: Color {
        // 颜色只看已用百分比，与显示口径无关。
        Theme.urgencyColor(worstWindow?.usedPercent)
    }

    func countdownText(now: Date) -> String? {
        guard let window = worstWindow else { return nil }
        guard window.resetAt != nil else { return String(localized: "重置时间未知") }
        return String(localized: "\(Format.shortCountdown(until: window.resetAt, now: now))后重置")
    }

    func accessibilityDescription(now: Date, mode: QuotaDisplayMode) -> String {
        let title = windowTitleDisplay ?? String(localized: "额度")
        let value: String
        if let window = worstWindow {
            value = QuotaDisplayFormatter(mode: mode).accessibilityText(forUsed: window.usedPercent)
        } else {
            value = String(localized: "余额 \(primaryDisplay(mode: mode))")
        }
        if let countdown = countdownText(now: now) {
            return String(localized: "\(name)，\(title)，\(value)，\(countdown)")
        }
        return String(localized: "\(name)，\(title)，\(value)")
    }
}
