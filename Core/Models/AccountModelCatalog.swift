import Foundation

/// 一个账号的模型目录缓存。刷新失败时保留上一次成功结果，只更新 issue。
struct AccountModelCatalog: Codable, Hashable, Identifiable, Sendable {
    var accountID: UUID
    var provider: ProviderID
    var fetchedAt: Date
    var models: [ModelInfo]
    var issue: UsageIssue?

    var id: UUID { accountID }
}
