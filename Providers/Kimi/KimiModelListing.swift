import Foundation

struct KimiModelListing: ModelListing {
    let provider: ProviderID = .kimi

    private static let url = URL(string: "https://api.moonshot.cn/v1/models")!

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Kimi 会话令牌"))
        }
        let response = try await HTTPClient.get(
            Self.url,
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        try ModelListingSupport.ensureSuccess(response, provider: provider)
        return try Self.parse(response)
    }

    static func parse(_ response: HTTPResponse) throws -> [ModelInfo] {
        let root = try ModelListingSupport.root(response, provider: .kimi)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .kimi)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .kimi)
        )
    }
}
