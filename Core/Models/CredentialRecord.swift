import Foundation

/// 每个账号唯一的一份秘密凭证，整份以 JSON 形式存进 Keychain 单项。
struct CredentialRecord: Codable, Hashable, Sendable {
    var kind: ProviderID.CredentialKind
    var apiKey: String?
    var accessToken: String?
    var refreshToken: String?
    var expiresAt: Date?
    /// ChatGPT account id 等随 token 下发的标识。
    var externalAccountID: String?
    var idToken: String?
    /// 导入时附带的套餐提示（例如 Claude 的 subscriptionType），非秘密。
    var planHint: String?
    var importedAt: Date

    init(
        kind: ProviderID.CredentialKind,
        apiKey: String? = nil,
        accessToken: String? = nil,
        refreshToken: String? = nil,
        expiresAt: Date? = nil,
        externalAccountID: String? = nil,
        idToken: String? = nil,
        planHint: String? = nil,
        importedAt: Date = .now
    ) {
        self.kind = kind
        self.apiKey = apiKey
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.externalAccountID = externalAccountID
        self.idToken = idToken
        self.planHint = planHint
        self.importedAt = importedAt
    }

    var isExpiringSoon: Bool {
        guard let expiresAt else { return false }
        return expiresAt.timeIntervalSinceNow < 300
    }

    /// 只用于界面展示的摘要，绝不包含 token 内容。
    var summary: String {
        switch kind {
        case .apiKey:
            "API Key"
        case .oauthJSON:
            refreshToken == nil ? String(localized: "OAuth 访问令牌") : String(localized: "OAuth 凭证（可自动刷新）")
        }
    }
}
