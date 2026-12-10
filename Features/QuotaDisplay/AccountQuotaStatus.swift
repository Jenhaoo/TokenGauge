import Foundation

/// 账号在「没有可展示额度」时的中性展示状态。
/// 自定义站点不提供额度接口，应显示说明文案，而不是 0% 或错误。
enum AccountQuotaStatus: Equatable, Sendable {
    case available
    case notProvided
    case notRefreshed

    static func resolve(provider: ProviderID, usage: ProviderUsage?) -> AccountQuotaStatus {
        guard let usage else {
            return provider == .custom ? .notProvided : .notRefreshed
        }
        guard !usage.hasQuotaData else { return .available }
        return provider == .custom ? .notProvided : .notRefreshed
    }

    var title: String {
        switch self {
        case .available: ""
        case .notProvided: String(localized: "未提供额度接口")
        case .notRefreshed: String(localized: "尚未刷新")
        }
    }
}
