import Foundation

/// 快照里持久化的窗口标题、附加信息与错误文案是在创建时本地化的。
/// 切换 App 语言后按当前语言重新解析，避免英文界面继续显示旧的中文文案。
enum LocalizedSnapshotText {
    /// 当前 App 是否运行在英文界面。
    static var prefersEnglish: Bool {
        Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true
    }

    static func resolve(_ raw: String) -> String {
        resolve(raw) { String(localized: String.LocalizationValue($0)) }
    }

    /// 查找函数可注入，测试用真实的 en.lproj 表验证英文解析。
    static func resolve(_ raw: String, lookup: (String) -> String) -> String {
        guard !raw.isEmpty else { return raw }
        let localized = lookup(raw)
        if localized != raw { return localized }

        // 形如「Opus 每周」的动态窗口标题对应 String Catalog 的「%@ 每周」。
        if raw.hasSuffix("每周") {
            let prefix = String(raw.dropLast(2)).trimmingCharacters(in: .whitespaces)
            let weekly = lookup("每周")
            return prefix.isEmpty ? weekly : "\(prefix) \(weekly)"
        }
        if raw.hasSuffix("每月") {
            let prefix = String(raw.dropLast(2)).trimmingCharacters(in: .whitespaces)
            let monthly = lookup("每月")
            return prefix.isEmpty ? monthly : "\(prefix) \(monthly)"
        }
        return raw
    }
}

extension QuotaWindow {
    var displayTitle: String { LocalizedSnapshotText.resolve(title) }
    var displayDetail: String? { detail.map { LocalizedSnapshotText.resolve($0) } }
}

extension UsageNote {
    var displayLabel: String { LocalizedSnapshotText.resolve(label) }
    var displayValue: String { LocalizedSnapshotText.resolve(value) }
}

extension UsageIssue {
    var displayMessage: String {
        let resolved = LocalizedSnapshotText.resolve(message)
        guard LocalizedSnapshotText.prefersEnglish,
              resolved.range(of: "\\p{Han}", options: .regularExpression) != nil
        else { return resolved }

        // 带插值的旧错误文案没有对应 catalog key，英文环境下退回按类型生成的通用提示。
        switch kind {
        case .invalidCredential: return String(localized: "凭证失效，请重新导入")
        case .rateLimited: return String(localized: "请求过于频繁，请稍后重试")
        case .network: return String(localized: "网络不可用或请求超时，请稍后重试")
        case .parsing, .unavailable: return kind.title
        }
    }
}
