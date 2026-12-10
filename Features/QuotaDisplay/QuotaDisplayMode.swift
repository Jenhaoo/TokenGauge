import Foundation

/// 额度显示口径：已用（默认）或剩余（可用）。
/// 内部数据始终保存「已用百分比」，口径只影响展示换算。
enum QuotaDisplayMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case used
    case remaining

    /// 本机偏好键；与小组件快照共用同一份口径。
    static let storageKey = "quotaDisplayMode"

    var id: String { rawValue }

    /// 设置页与列标题使用的名称。
    var title: String {
        switch self {
        case .used: String(localized: "已用")
        case .remaining: String(localized: "剩余")
        }
    }

    static func stored(in defaults: UserDefaults = .standard) -> QuotaDisplayMode {
        defaults.string(forKey: storageKey)
            .flatMap(QuotaDisplayMode.init(rawValue:))
            ?? .used
    }

    func store(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.storageKey)
    }

    static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
