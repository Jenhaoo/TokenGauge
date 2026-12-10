import SwiftUI

/// 把内部的「已用百分比」换算成当前口径的显示值与进度条填充。
/// 颜色与紧急度始终按已用判断，与口径无关。
struct QuotaDisplayFormatter: Sendable {
    let mode: QuotaDisplayMode

    init(mode: QuotaDisplayMode) {
        self.mode = mode
    }

    /// 当前口径下的百分比，0...100；输入为空时返回 nil。
    func displayPercent(forUsed usedPercent: Double?) -> Double? {
        guard let usedPercent else { return nil }
        let used = max(0, min(100, usedPercent))
        switch mode {
        case .used:
            return used
        case .remaining:
            return 100 - used
        }
    }

    /// 进度条填充百分比，0...100。
    func fillPercent(forUsed usedPercent: Double?) -> Double {
        displayPercent(forUsed: usedPercent) ?? 0
    }

    /// 行内百分比文字：已用为「85%」，剩余为「剩余 15%」。
    func percentText(forUsed usedPercent: Double?) -> String {
        guard let value = displayPercent(forUsed: usedPercent) else { return "—" }
        switch mode {
        case .used:
            return "\(Int(value.rounded()))%"
        case .remaining:
            return String(localized: "剩余 \(Int(value.rounded()))%")
        }
    }

    /// 紧凑场景（列表迷你条）：已用为「85%」，剩余为「剩余15%」。
    func compactPercentText(forUsed usedPercent: Double?) -> String {
        guard let value = displayPercent(forUsed: usedPercent) else { return "—" }
        switch mode {
        case .used:
            return "\(Int(value.rounded()))%"
        case .remaining:
            return String(localized: "剩余\(Int(value.rounded()))%")
        }
    }

    /// 窄容器的纯百分比文字：两种口径都只返回「15%」，不带口径前缀。
    /// 用于系统竖胶囊这类极窄区域，放不下完整文案时退化显示。
    func barePercentText(forUsed usedPercent: Double?) -> String {
        guard let value = displayPercent(forUsed: usedPercent) else { return "—" }
        return "\(Int(value.rounded()))%"
    }

    /// 无障碍朗读：始终带口径，例如「已用 85%」「剩余 15%」。
    func accessibilityText(forUsed usedPercent: Double?) -> String {
        guard let value = displayPercent(forUsed: usedPercent) else { return String(localized: "额度未知") }
        return "\(mode.title) \(Int(value.rounded()))%"
    }

    /// 额度列表的百分比列标题。
    var columnTitle: String { mode.title }

    /// 颜色只看已用百分比：已用 90% 在两种口径下都是红色。
    func urgencyColor(forUsed usedPercent: Double?) -> Color {
        Theme.urgencyColor(usedPercent)
    }
}
