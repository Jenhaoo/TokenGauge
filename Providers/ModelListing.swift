import Foundation

/// 供应商模型列表的统一入口。每家供应商一个实现，放在 Providers/Models/。
protocol ModelListing: Sendable {
    var provider: ProviderID { get }
    func fetchModels(account: Account, credential: CredentialRecord) async throws -> [ModelInfo]
}

enum ModelListingRegistry {
    private static let listings: [ProviderID: any ModelListing] = {
        let all: [any ModelListing] = [
            AnthropicModelListing(),
            CodexModelListing(),
            GeminiModelListing(),
            DeepSeekModelListing(),
            DeepInfraModelListing(),
            OpenRouterModelListing(),
            KimiModelListing(),
            ZAIModelListing(),
            AlibabaModelListing(),
            OpenCodeGoModelListing(),
            NewAPIModelListing(),
            CustomModelListing()
        ]
        return Dictionary(uniqueKeysWithValues: all.map { ($0.provider, $0) })
    }()

    static func listing(for provider: ProviderID) -> any ModelListing {
        guard let listing = listings[provider] else {
            preconditionFailure("未注册的模型列表实现：\(provider.rawValue)")
        }
        return listing
    }
}

/// 各供应商共用的请求兜底与 OpenAI 风格解析。
enum ModelListingSupport {
    /// 404/405/501 视为“未提供模型列表接口”，不当作整页失败。
    static func ensureSuccess(_ response: HTTPResponse, provider: ProviderID) throws {
        if (200..<300).contains(response.statusCode) { return }
        if [404, 405, 501].contains(response.statusCode) {
            throw UsageError(.unavailable, String(localized: "该供应商未提供模型列表接口（HTTP \(response.statusCode)）"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
    }

    static func root(_ response: HTTPResponse, provider: ProviderID) throws -> [String: Any] {
        guard let root = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "\(provider.displayName) 返回了无法解析的模型列表"))
        }
        return root
    }

    static func entries(in root: [String: Any], key: String, provider: ProviderID) throws -> [[String: Any]] {
        guard let entries = root[key] as? [[String: Any]] else {
            throw UsageError(.parsing, String(localized: "\(provider.displayName) 的模型列表格式无法识别"))
        }
        return entries
    }

    /// OpenAI 兼容的 data[] 形状：id 必需，其余字段尽量宽松地读取。
    static func openAIEntries(_ entries: [[String: Any]], provider: ProviderID, currency: String = "USD") -> [ModelInfo] {
        entries.compactMap { openAIEntry($0) }
    }

    static func openAIEntry(_ entry: [String: Any]) -> ModelInfo? {
        guard let id = JSONValue.string(entry["id"]) else { return nil }
        let name = JSONValue.string(entry["display_name"])
            ?? JSONValue.string(entry["name"])
            ?? id
        let context = firstInt(
            ["context_length", "context_window", "max_context_length", "max_input_tokens", "input_token_limit"],
            in: entry
        )
        let output = firstInt(
            ["max_output_tokens", "output_token_limit", "max_completion_tokens"],
            in: entry
        )
        let created = DateParsing.epoch(entry["created"]) ?? DateParsing.iso8601(entry["created_at"])
        return ModelInfo(
            modelID: id,
            displayName: name,
            contextLength: context,
            outputLimit: output,
            pricing: nil,
            createdAt: created,
            ownedBy: JSONValue.string(entry["owned_by"]),
            modelDescription: JSONValue.string(entry["description"]),
            isReasoning: ModelTagging.isReasoning(id: id, name: name, raw: entry),
            rawJSON: RawJSON.pretty(entry)
        )
    }

    static func sorted(_ models: [ModelInfo]) -> [ModelInfo] {
        models.sorted { lhs, rhs in
            let nameOrder = lhs.displayName.localizedStandardCompare(rhs.displayName)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return lhs.modelID < rhs.modelID
        }
    }

    static func firstInt(_ keys: [String], in object: [String: Any]) -> Int? {
        for key in keys {
            if let value = JSONValue.int(object[key]) { return value }
        }
        return nil
    }
}
