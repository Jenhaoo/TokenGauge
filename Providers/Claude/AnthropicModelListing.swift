import Foundation

struct AnthropicModelListing: ModelListing {
    let provider: ProviderID = .claude

    private static let url = URL(string: "https://api.anthropic.com/v1/models?limit=100")!

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        var headers = [
            "Accept": "application/json",
            "anthropic-version": "2023-06-01"
        ]
        switch credential.kind {
        case .apiKey:
            guard let key = credential.apiKey else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Claude API Key"))
            }
            headers["x-api-key"] = key
        case .oauthJSON:
            guard let token = credential.accessToken else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Claude OAuth 访问令牌"))
            }
            headers["Authorization"] = "Bearer \(token)"
        }

        let response = try await HTTPClient.get(Self.url, headers: headers, timeout: 20)
        try ModelListingSupport.ensureSuccess(response, provider: provider)
        return try Self.parse(response)
    }

    static func parse(_ response: HTTPResponse) throws -> [ModelInfo] {
        let root = try ModelListingSupport.root(response, provider: .claude)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .claude)
        let models = entries.compactMap { entry -> ModelInfo? in
            guard let id = JSONValue.string(entry["id"]) else { return nil }
            let name = JSONValue.string(entry["display_name"]) ?? id
            return ModelInfo(
                modelID: id,
                displayName: name,
                createdAt: DateParsing.iso8601(entry["created_at"]),
                ownedBy: JSONValue.string(entry["type"]),
                isReasoning: ModelTagging.isReasoning(id: id, name: name, raw: entry),
                rawJSON: RawJSON.pretty(entry)
            )
        }
        return ModelListingSupport.sorted(models)
    }
}
