import Foundation

enum Format {
    static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))%"
    }

    static func remainingPercent(_ window: QuotaWindow) -> String {
        guard let remaining = window.remainingPercent else { return "—" }
        return String(localized: "剩余 \(Int(remaining.rounded()))%")
    }

    static func countdown(until date: Date?, now: Date = .now) -> String {
        guard let date else { return String(localized: "重置时间未知") }
        let seconds = Int(date.timeIntervalSince(now))
        if seconds <= 0 { return String(localized: "即将重置") }
        if seconds < 60 { return String(localized: "\(seconds) 秒后重置") }
        let minutes = seconds / 60
        if minutes < 60 { return String(localized: "\(minutes) 分钟后重置") }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest == 0 ? String(localized: "\(hours) 小时后重置") : String(localized: "\(hours) 小时 \(rest) 分后重置")
        }
        let days = hours / 24
        let restHours = hours % 24
        return restHours == 0 ? String(localized: "\(days) 天后重置") : String(localized: "\(days) 天 \(restHours) 小时后重置")
    }

    /// 紧凑倒计时，供额度行内并排显示，例如“2时13分”“3天5时”。
    static func shortCountdown(until date: Date?, now: Date = .now) -> String {
        guard let date else { return "—" }
        let seconds = Int(date.timeIntervalSince(now))
        if seconds <= 0 { return String(localized: "即将") }
        let minutes = max(1, seconds / 60)
        if minutes < 60 { return String(localized: "\(minutes)分") }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest == 0 ? String(localized: "\(hours)时") : String(localized: "\(hours)时\(rest)分")
        }
        let days = hours / 24
        let restHours = hours % 24
        return restHours == 0 ? String(localized: "\(days)天") : String(localized: "\(days)天\(restHours)时")
    }

    /// 列表迷你条上的短标签。
    static func windowLabel(_ window: QuotaWindow) -> String {
        switch window.kind {
        case .session: return String(localized: "5时")
        case .weekly: return String(localized: "周")
        case .monthly: return String(localized: "月")
        case .time: return "MCP"
        case .model:
            var label = window.displayTitle
            for suffix in [String(localized: "每周窗口"), String(localized: "每周额度"), String(localized: "每周"), String(localized: "窗口"), String(localized: "额度")] {
                label = label.replacingOccurrences(of: suffix, with: "")
            }
            label = label.trimmingCharacters(in: .whitespaces)
            return label.isEmpty ? String(localized: "模型") : label
        }
    }

    static func relative(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return String(localized: "尚未刷新") }
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 10 { return String(localized: "刚刚") }
        if seconds < 60 { return String(localized: "\(seconds) 秒前") }
        if seconds < 3600 { return String(localized: "\(seconds / 60) 分钟前") }
        if seconds < 86400 { return String(localized: "\(seconds / 3600) 小时前") }
        if seconds < 172_800 { return String(localized: "昨天") }
        return date.formatted(.dateTime.month().day().hour().minute())
    }

    static func money(_ amount: Decimal, currency: String) -> String {
        amount.formatted(.currency(code: currency).locale(Locale.current))
    }

    static func balanceDetail(_ balance: Balance) -> String? {
        if let paid = balance.paid, let granted = balance.granted {
            return String(localized: "充值 \(money(paid, currency: balance.currency)) · 赠送 \(money(granted, currency: balance.currency))")
        }
        if let used = balance.used, let total = balance.total {
            return String(localized: "累计 \(money(total, currency: balance.currency)) · 已用 \(money(used, currency: balance.currency))")
        }
        return nil
    }

    static func windowLength(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        if seconds >= 86400 {
            let days = Int((seconds / 86400).rounded())
            return String(localized: "\(days) 天窗口")
        }
        let hours = Int((seconds / 3600).rounded())
        return String(localized: "\(hours) 小时窗口")
    }
}
