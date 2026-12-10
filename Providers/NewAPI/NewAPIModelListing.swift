import Foundation

/// New API 实例的模型目录。接口是 OpenAI 形状：`GET {base}/v1/models` → `data[].id`。
struct NewAPIModelListing: ModelListing {
    let provider: ProviderID = .newapi

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey, !key.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "缺少 New API Key"))
        }
        let base = try NewAPIBaseURL.resolve(account.configuration.baseURL)
        let response = try await HTTPClient.get(
            base.appendingPathComponent("v1/models"),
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
        let root = try ModelListingSupport.root(response, provider: .newapi)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .newapi)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .newapi)
        )
    }
}
