import Foundation

struct AlibabaModelListing: ModelListing {
    let provider: ProviderID = .alibaba

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少阿里云百炼 API Key"))
        }
        let response = try await HTTPClient.get(
            AlibabaBaseURL.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .alibaba)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .alibaba)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .alibaba)
        )
    }
}
