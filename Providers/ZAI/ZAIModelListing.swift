import Foundation

struct ZAIModelListing: ModelListing {
    let provider: ProviderID = .zai

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Z.ai API Key"))
        }
        let response = try await HTTPClient.get(
            ZAIBaseURL.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .zai)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .zai)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .zai)
        )
    }
}
