import Foundation

/// 供应商的接入类型。声明顺序即新增账号页的分组展示顺序。
enum ProviderCategory: String, CaseIterable, Identifiable, Sendable {
    /// 套餐订阅额度（OAuth 或订阅 token）。
    case subscription
    /// 官方 API 直连。
    case apiKey
    /// 中转站 / 聚合网关。
    case gateway

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .subscription: String(localized: "订阅")
        case .apiKey: "API Key"
        case .gateway: String(localized: "聚合网关")
        }
    }
}
