import Foundation

/// DeepInfra 的模型目录：`GET /v1/openai/models`，元数据位于每个条目的 `metadata` 下。
struct DeepInfraModelListing: ModelListing {
    let provider: ProviderID = .deepinfra

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey, !key.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "缺少 DeepInfra API Key"))
        }
        let response = try await HTTPClient.get(
            DeepInfraBaseURL.modelsURL(for: account.configuration),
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
        let root = try ModelListingSupport.root(response, provider: .deepinfra)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .deepinfra)
        let models = entries.compactMap { entry -> ModelInfo? in
            guard let id = JSONValue.string(entry["id"]) else { return nil }
            let metadata = entry["metadata"] as? [String: Any]
            let pricingObject = metadata?["pricing"] as? [String: Any]
            let input = perMillion(pricingObject?["input_tokens"])
            let output = perMillion(pricingObject?["output_tokens"])
            let pricing: ModelPricing? = (input != nil || output != nil)
                ? ModelPricing(inputPerMillion: input, outputPerMillion: output, currency: "USD")
                : nil
            let tags = metadata?["tags"] as? [String] ?? []
            let reasoningTag = tags.contains { $0.lowercased().contains("reason") }
            return ModelInfo(
                modelID: id,
                displayName: id,
                contextLength: metadata.flatMap { JSONValue.int($0["context_length"]) },
                outputLimit: metadata.flatMap { JSONValue.int($0["max_tokens"]) },
                pricing: pricing,
                createdAt: DateParsing.epoch(entry["created"]),
                ownedBy: JSONValue.string(entry["owned_by"]),
                modelDescription: metadata.flatMap { JSONValue.string($0["description"]) },
                isReasoning: reasoningTag || ModelTagging.isReasoning(id: id, name: id, raw: entry),
                rawJSON: RawJSON.pretty(entry)
            )
        }
        return ModelListingSupport.sorted(models)
    }

    /// DeepInfra 的 metadata.pricing 已是每 100 万 tokens 的美元价格。
    private static func perMillion(_ value: Any?) -> Double? {
        guard let number = JSONValue.double(value), number.isFinite, number >= 0 else { return nil }
        return number
    }
}
