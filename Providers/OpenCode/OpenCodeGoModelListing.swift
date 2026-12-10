import Foundation

struct OpenCodeGoModelListing: ModelListing {
    let provider: ProviderID = .opencodeGo

    private static let url = URL(string: "https://opencode.ai/zen/go/v1/models")!

    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo] {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 OpenCode Zen API Key"))
        }
        let response = try await HTTPClient.get(
            Self.url,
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
        let root = try ModelListingSupport.root(response, provider: .opencodeGo)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .opencodeGo)
        let models = entries.compactMap { entry -> ModelInfo? in
            guard var model = ModelListingSupport.openAIEntry(entry) else { return nil }
            enrich(&model, with: entry)
            return model
        }
        return ModelListingSupport.sorted(models)
    }

    /// OpenCode Go 在 OpenAI 基本字段之外返回限制、价格、能力、模态等富元数据。
    private static func enrich(_ model: inout ModelInfo, with entry: [String: Any]) {
        if let limit = entry["limit"] as? [String: Any] {
            if let context = JSONValue.int(limit["context"]) { model.contextLength = context }
            if let output = JSONValue.int(limit["output"]) { model.outputLimit = output }
        }

        let textCost = (entry["cost"] as? [String: Any])?["text"] as? [String: Any]
        let inputCost = textCost?["input"] as? [String: Any]
        let outputCost = textCost?["output"] as? [String: Any]
        let input = JSONValue.double(inputCost?["price"])
        let output = JSONValue.double(outputCost?["price"])
        let cacheRead = JSONValue.double((inputCost?["cache"] as? [String: Any])?["read"])
        if input != nil || output != nil || cacheRead != nil {
            model.pricing = ModelPricing(
                inputPerMillion: input,
                outputPerMillion: output,
                currency: "USD"
            )
        }
        model.cacheReadPricePerMillion = cacheRead

        let capabilities = entry["capabilities"] as? [String: Any]
        if let reasoning = capabilities?["reasoning"] as? [String: Any] {
            if let supported = reasoning["supported"] as? Bool { model.isReasoning = supported }
            model.reasoningEfforts = reasoning["effort"] as? [String]
        }
        if let tools = capabilities?["tools"] as? [String: Any] {
            model.supportsTools = tools["supported"] as? Bool
        }
        model.supportsStructuredOutput = capabilities?["structured_output"] as? Bool
        model.supportsTemperature = capabilities?["temperature"] as? Bool
        model.supportsTopP = capabilities?["top_p"] as? Bool
        model.supportsTopK = capabilities?["top_k"] as? Bool
        model.supportsSystemUpdates = capabilities?["system_updates"] as? Bool
        model.supportsEffortUpdates = capabilities?["effort_updates"] as? Bool

        let modalities = entry["modalities"] as? [String: Any]
        model.inputModalities = modalities?["input"] as? [String]
        model.outputModalities = modalities?["output"] as? [String]

        model.knowledge = JSONValue.string(entry["knowledge"])
        model.releaseDate = JSONValue.string(entry["release_date"])
        model.family = JSONValue.string(entry["family"])
        model.canonicalID = JSONValue.string(entry["canonical_id"])
        model.openWeights = entry["open_weights"] as? Bool

        if let usage = (entry["go"] as? [String: Any])?["monthly_usage"] as? [String: Any] {
            let monthlyUsage = ModelMonthlyUsage(
                go: JSONValue.int(usage["go"]),
                goPlus: JSONValue.int(usage["go-plus"]),
                goTeams: JSONValue.int(usage["go-teams"])
            )
            if monthlyUsage.hasValues { model.monthlyUsage = monthlyUsage }
        }
    }
}
