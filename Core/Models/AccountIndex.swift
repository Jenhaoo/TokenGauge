import Foundation

/// 通过 iCloud 钥匙串同步的账号索引：只含公开元数据，绝不包含凭证。
struct AccountIndex: Codable, Equatable, Sendable {
    /// 索引格式版本。账号字段只增不改，旧版本仍可解码。
    static let currentSchemaVersion = 2

    var schemaVersion: Int
    var accounts: [Account]

    init(accounts: [Account], schemaVersion: Int = AccountIndex.currentSchemaVersion) {
        self.schemaVersion = schemaVersion
        self.accounts = accounts
    }
}
