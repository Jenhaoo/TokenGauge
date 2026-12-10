import Foundation

struct CodexModelListing: ModelListing {
    let provider: ProviderID = .codex

    private static let url = URL(string: "https://api.openai.com/v1/models")!

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let token = credential.accessToken ?? credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 OpenAI 访问令牌"))
        }
        let response = try await HTTPClient.get(
            Self.url,
            headers: [
                "Authorization": "Bearer \(token)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        try ModelListingSupport.ensureSuccess(response, provider: provider)
        return try Self.parse(response)
    }

    static func parse(_ response: HTTPResponse) throws -> [ModelInfo] {
        let root = try ModelListingSupport.root(response, provider: .codex)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .codex)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .codex)
        )
    }
}
