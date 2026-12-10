import Foundation

struct GeminiModelListing: ModelListing {
    let provider: ProviderID = .gemini

    private static let baseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        var components = URLComponents(url: Self.baseURL, resolvingAgainstBaseURL: false)
        var headers = ["Accept": "application/json"]
        switch credential.kind {
        case .apiKey:
            guard let key = credential.apiKey else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Gemini API Key"))
            }
            components?.queryItems = [URLQueryItem(name: "key", value: key)]
        case .oauthJSON:
            guard let token = credential.accessToken else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Gemini OAuth 访问令牌"))
            }
            headers["Authorization"] = "Bearer \(token)"
        }

        guard let url = components?.url else {
            throw UsageError(.unavailable, String(localized: "Gemini 模型列表地址无效"))
        }
        let response = try await HTTPClient.get(url, headers: headers, timeout: 20)
        try ModelListingSupport.ensureSuccess(response, provider: provider)
        return try Self.parse(response)
    }

    static func parse(_ response: HTTPResponse) throws -> [ModelInfo] {
        let root = try ModelListingSupport.root(response, provider: .gemini)
        let entries = try ModelListingSupport.entries(in: root, key: "models", provider: .gemini)
        let models = entries.compactMap { entry -> ModelInfo? in
            guard let rawName = JSONValue.string(entry["name"]) else { return nil }
            let id = rawName.hasPrefix("models/") ? String(rawName.dropFirst("models/".count)) : rawName
            let name = JSONValue.string(entry["displayName"]) ?? id
            return ModelInfo(
                modelID: id,
                displayName: name,
                contextLength: JSONValue.int(entry["inputTokenLimit"]),
                outputLimit: JSONValue.int(entry["outputTokenLimit"]),
                createdAt: DateParsing.iso8601(entry["createTime"]) ?? DateParsing.epoch(entry["created"]),
                modelDescription: JSONValue.string(entry["description"]),
                isReasoning: ModelTagging.isReasoning(id: id, name: name, raw: entry),
                rawJSON: RawJSON.pretty(entry)
            )
        }
        return ModelListingSupport.sorted(models)
    }
}
