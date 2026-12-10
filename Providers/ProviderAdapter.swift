import Foundation

struct ProviderFetchResult: Sendable {
    var usage: ProviderUsage
    /// 刷新 OAuth 后返回新凭证，由 UsageStore 写回 Keychain。
    var refreshedCredential: CredentialRecord? = nil
}

/// 所有供应商适配器实现这一协议。新增供应商只需新增一个文件并注册到 ProviderRegistry。
protocol ProviderAdapter: Sendable {
    var provider: ProviderID { get }
    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult
}
