import Foundation

/// 模型定价，统一折算为每 100 万 tokens。接口没有返回价格时整体为 nil。
struct ModelPricing: Codable, Hashable, Sendable {
    var inputPerMillion: Double?
    var outputPerMillion: Double?
    var currency: String

    var hasValues: Bool {
        inputPerMillion != nil || outputPerMillion != nil
    }

    /// 只有输入、输出都明确为 0 时才标记免费，避免把“未提供价格”当成免费。
    var isFree: Bool {
        guard let input = inputPerMillion, let output = outputPerMillion else { return false }
        return input == 0 && output == 0
    }

    var currencySymbol: String {
        switch currency.uppercased() {
        case "USD": "$"
        case "CNY": "¥"
        case "EUR": "€"
        case "GBP": "£"
        default: currency.uppercased() + " "
        }
    }

    /// 行内摘要，例如“入 $3 · 出 $15 / 1M”。
    var summary: String? {
        guard hasValues else { return nil }
        var parts: [String] = []
        if let input = inputPerMillion {
            parts.append(String(localized: "入 \(money(input))"))
        }
        if let output = outputPerMillion {
            parts.append(String(localized: "出 \(money(output))"))
        }
        return parts.joined(separator: " · ") + " / 1M"
    }

    func inputText() -> String? {
        inputPerMillion.map(money)
    }

    func outputText() -> String? {
        outputPerMillion.map(money)
    }

    private func money(_ value: Double) -> String {
        currencySymbol + Self.number(value)
    }

    /// 去尾零的紧凑数字，价格量级从 0.0001 到几十都适用。
    static func number(_ value: Double) -> String {
        guard value.isFinite, value >= 0 else { return "—" }
        if value == 0 { return "0" }
        let digits = value < 0.01 ? 6 : (value < 1 ? 4 : 2)
        var text = String(format: "%.\(digits)f", value)
        while text.contains(".") && text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }
}
