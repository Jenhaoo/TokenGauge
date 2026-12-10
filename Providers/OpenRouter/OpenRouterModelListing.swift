import Foundation

struct OpenRouterModelListing: ModelListing {
    let provider: ProviderID = .openrouter

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 OpenRouter API Key"))
        }
        let response = try await HTTPClient.get(
            OpenRouterBaseURL.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .openrouter)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .openrouter)
        let models = entries.compactMap { entry -> ModelInfo? in
            guard let id = JSONValue.string(entry["id"]) else { return nil }
            let name = JSONValue.string(entry["name"]) ?? id
            let pricingObject = entry["pricing"] as? [String: Any]
            let input = perMillion(pricingObject?["prompt"])
            let output = perMillion(pricingObject?["completion"])
            let pricing: ModelPricing? = (input != nil || output != nil)
                ? ModelPricing(inputPerMillion: input, outputPerMillion: output, currency: "USD")
                : nil
            let topProvider = entry["top_provider"] as? [String: Any]
            return ModelInfo(
                modelID: id,
                displayName: name,
                contextLength: JSONValue.int(entry["context_length"]),
                outputLimit: topProvider.flatMap { JSONValue.int($0["max_completion_tokens"]) },
                pricing: pricing,
                createdAt: DateParsing.epoch(entry["created"]),
                modelDescription: JSONValue.string(entry["description"]),
                isReasoning: ModelTagging.isReasoning(id: id, name: name, raw: entry),
                rawJSON: RawJSON.pretty(entry)
            )
        }
        return ModelListingSupport.sorted(models)
    }

    /// OpenRouter 的价格是每 token 的美元字符串，这里换算成每 100 万 tokens。
    private static func perMillion(_ value: Any?) -> Double? {
        guard let number = JSONValue.double(value), number >= 0 else { return nil }
        return number * 1_000_000
    }
}
