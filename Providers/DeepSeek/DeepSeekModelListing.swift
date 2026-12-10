import Foundation

struct DeepSeekModelListing: ModelListing {
    let provider: ProviderID = .deepseek

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 DeepSeek API Key"))
        }
        let response = try await HTTPClient.get(
            DeepSeekBaseURL.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .deepseek)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .deepseek)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .deepseek)
        )
    }
}
