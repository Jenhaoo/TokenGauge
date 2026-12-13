import Foundation

/// DeepInfra 的接入地址：官方默认 `https://api.deepinfra.com`，账号可覆盖为自建镜像/代理。
enum DeepInfraBaseURL {
    static let defaultBaseURL = URL(string: "https://api.deepinfra.com")!

    static func baseURL(for configuration: AccountConfiguration) throws -> URL {
        try ProviderBaseURL.resolve(configuration.baseURL, fallback: defaultBaseURL)
    }

    /// `GET /v1/me?checklist=true`，checklist 里包含余额与账单信息。
    static func usageURL(for configuration: AccountConfiguration) throws -> URL {
        guard let endpoint = ProviderBaseURL.endpoint(
            base: try baseURL(for: configuration),
            path: "/v1/me"
        ), var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        else {
            throw UsageError(.unavailable, String(localized: "DeepInfra 用量地址无效"))
        }
        components.queryItems = [URLQueryItem(name: "checklist", value: "true")]
        guard let url = components.url else {
            throw UsageError(.unavailable, String(localized: "DeepInfra 用量地址无效"))
        }
        return url
    }

    /// OpenAI 兼容的模型列表：`GET /v1/openai/models`。
    static func modelsURL(for configuration: AccountConfiguration) throws -> URL {
        guard let url = ProviderBaseURL.endpoint(
            base: try baseURL(for: configuration),
            path: "/v1/openai/models"
        ) else {
            throw UsageError(.unavailable, String(localized: "DeepInfra 模型列表地址无效"))
        }
        return url
    }
}
