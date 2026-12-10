import Foundation

/// 通用自定义站点（OpenAI 兼容）。
///
/// 各站点的余额/额度接口并不统一，本版不抓取用量：每次刷新成功返回空用量，
/// 界面显示「未提供额度接口」的中性状态，不显示 0% 或错误。
struct CustomAdapter: ProviderAdapter {
    let provider: ProviderID = .custom

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        ProviderFetchResult(usage: ProviderUsage())
    }
}
