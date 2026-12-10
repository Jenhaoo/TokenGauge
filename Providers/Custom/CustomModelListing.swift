import Foundation

/// 自定义站点的模型目录。接口按 OpenAI 兼容形状：`GET {base}/{路径}` → `data[].id`。
struct CustomModelListing: ModelListing {
    let provider: ProviderID = .custom

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey, !key.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "缺少自定义站点 API Key"))
        }
        let response = try await HTTPClient.get(
            CustomSite.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .custom)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .custom)
        return ModelListingSupport.sorted(
            ModelListingSupport.openAIEntries(entries, provider: .custom)
        )
    }
}
