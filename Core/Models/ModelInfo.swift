import Foundation

/// 一条模型目录记录。所有字段都可缺失，解析时只填充接口真正返回的内容。
struct ModelInfo: Codable, Hashable, Identifiable, Sendable {
    var modelID: String
    var displayName: String
    var contextLength: Int?
    var outputLimit: Int?
    var pricing: ModelPricing?
    var createdAt: Date?
    var ownedBy: String?
    var modelDescription: String?
    var isReasoning: Bool
    var rawJSON: String?

    /// 以下字段仅 OpenCode Go 等返回富元数据的接口会填充，其余供应商保持 nil。
    var cacheReadPricePerMillion: Double?
    var reasoningEfforts: [String]?
    var supportsTools: Bool?
    var supportsStructuredOutput: Bool?
    var supportsTemperature: Bool?
    var supportsTopP: Bool?
    var supportsTopK: Bool?
    var supportsSystemUpdates: Bool?
    var supportsEffortUpdates: Bool?
    var inputModalities: [String]?
    var outputModalities: [String]?
    var knowledge: String?
    var releaseDate: String?
    var family: String?
    var canonicalID: String?
    var openWeights: Bool?
    var monthlyUsage: ModelMonthlyUsage?

    var id: String { modelID }

    var isFree: Bool {
        pricing?.isFree == true
    }

    /// 是否带有富元数据；详情页据此决定展示通用信息卡还是分区卡片。
    var hasRichMetadata: Bool {
        cacheReadPricePerMillion != nil || reasoningEfforts != nil
            || supportsTools != nil || supportsStructuredOutput != nil
            || supportsTemperature != nil || supportsTopP != nil || supportsTopK != nil
            || supportsSystemUpdates != nil || supportsEffortUpdates != nil
            || inputModalities != nil || outputModalities != nil
            || knowledge != nil || releaseDate != nil || family != nil
            || canonicalID != nil || openWeights != nil || monthlyUsage != nil
    }

    var contextText: String? {
        contextLength.map { String(localized: "\(Self.tokenCount($0)) 上下文") }
    }

    var outputText: String? {
        outputLimit.map { String(localized: "最多 \(Self.tokenCount($0)) 输出") }
    }

    /// 搜索只匹配模型 ID 与显示名称，忽略大小写和首尾空白。
    func matchesSearch(_ query: String) -> Bool {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return true }
        return modelID.lowercased().contains(normalized)
            || displayName.lowercased().contains(normalized)
    }

    init(
        modelID: String,
        displayName: String? = nil,
        contextLength: Int? = nil,
        outputLimit: Int? = nil,
        pricing: ModelPricing? = nil,
        createdAt: Date? = nil,
        ownedBy: String? = nil,
        modelDescription: String? = nil,
        isReasoning: Bool = false,
        rawJSON: String? = nil,
        cacheReadPricePerMillion: Double? = nil,
        reasoningEfforts: [String]? = nil,
        supportsTools: Bool? = nil,
        supportsStructuredOutput: Bool? = nil,
        supportsTemperature: Bool? = nil,
        supportsTopP: Bool? = nil,
        supportsTopK: Bool? = nil,
        supportsSystemUpdates: Bool? = nil,
        supportsEffortUpdates: Bool? = nil,
        inputModalities: [String]? = nil,
        outputModalities: [String]? = nil,
        knowledge: String? = nil,
        releaseDate: String? = nil,
        family: String? = nil,
        canonicalID: String? = nil,
        openWeights: Bool? = nil,
        monthlyUsage: ModelMonthlyUsage? = nil
    ) {
        self.modelID = modelID
        self.displayName = displayName ?? modelID
        self.contextLength = contextLength
        self.outputLimit = outputLimit
        self.pricing = pricing
        self.createdAt = createdAt
        self.ownedBy = ownedBy
        self.modelDescription = modelDescription
        self.isReasoning = isReasoning
        self.rawJSON = rawJSON
        self.cacheReadPricePerMillion = cacheReadPricePerMillion
        self.reasoningEfforts = reasoningEfforts
        self.supportsTools = supportsTools
        self.supportsStructuredOutput = supportsStructuredOutput
        self.supportsTemperature = supportsTemperature
        self.supportsTopP = supportsTopP
        self.supportsTopK = supportsTopK
        self.supportsSystemUpdates = supportsSystemUpdates
        self.supportsEffortUpdates = supportsEffortUpdates
        self.inputModalities = inputModalities
        self.outputModalities = outputModalities
        self.knowledge = knowledge
        self.releaseDate = releaseDate
        self.family = family
        self.canonicalID = canonicalID
        self.openWeights = openWeights
        self.monthlyUsage = monthlyUsage
    }

    static func tokenCount(_ value: Int) -> String {
        guard value > 0 else { return "0" }
        if value >= 1_000_000 {
            return compact(Double(value) / 1_000_000) + "M"
        }
        if value >= 1_000 {
            return compact(Double(value) / 1_000) + "K"
        }
        return "\(value)"
    }

    private static func compact(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() {
            return String(Int(rounded))
        }
        return String(format: "%.1f", rounded)
    }
}

/// OpenCode Go 各套餐的每月额度（单位与接口一致）。
struct ModelMonthlyUsage: Codable, Hashable, Sendable {
    var go: Int?
    var goPlus: Int?
    var goTeams: Int?

    var hasValues: Bool {
        go != nil || goPlus != nil || goTeams != nil
    }
}

/// 从模型标识或接口显式字段推断“推理”标签；没有依据时不加标签。
enum ModelTagging {
    static func isReasoning(id: String, name: String, raw: [String: Any]) -> Bool {
        if let explicit = raw["supports_reasoning"] as? Bool, explicit { return true }
        if let explicit = raw["reasoning"] as? Bool, explicit { return true }
        if let parameters = raw["supported_parameters"] as? [String],
           parameters.contains(where: { $0.lowercased().contains("reason") }) {
            return true
        }
        let haystack = (id + " " + name).lowercased()
        let markers = [
            "reasoner", "reasoning", "thinking", "-r1", "qwq", "o1-", "o3-", "o4-",
            "glm-z1", "magistral"
        ]
        return markers.contains { haystack.contains($0) }
    }
}

/// 把接口返回的单个模型对象转成适合详情页展示的缩进 JSON。
enum RawJSON {
    static func pretty(_ value: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(value) else { return nil }
        guard let data = try? JSONSerialization.data(
            withJSONObject: value,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        ) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
