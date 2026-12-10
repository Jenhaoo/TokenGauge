import Foundation

/// 通用自定义站点的接入地址。Base URL 按账号独立配置，可自带 `/v1`
/// （例如 `https://relay.example.com/v1`），模型列表路径拼在其后。
enum CustomSite {
    static let defaultModelListPath = "/models"

    static func baseURL(for configuration: AccountConfiguration) throws -> URL {
        guard let raw = configuration.baseURL,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw UsageError(.unavailable, String(localized: "该自定义站点账号缺少 Base URL，请删除后重新添加"))
        }
        return try ProviderBaseURL.normalize(raw)
    }

    /// 用户填写的路径统一补上前导 `/`；留空时使用 `/models`。
    static func normalizedModelListPath(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return defaultModelListPath }
        return trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
    }

    static func modelListPath(for configuration: AccountConfiguration) -> String {
        normalizedModelListPath(configuration.modelListPath)
    }

    static func modelsURL(for configuration: AccountConfiguration) throws -> URL {
        let base = try baseURL(for: configuration)
        guard let url = ProviderBaseURL.endpoint(base: base, path: modelListPath(for: configuration)) else {
            throw UsageError(.unavailable, String(localized: "无法拼接自定义站点的模型列表地址"))
        }
        return url
    }
}
