import Foundation

/// OpenRouter 的接入地址：官方默认 `https://openrouter.ai/api/v1`，账号可覆盖为自建镜像/代理。
enum OpenRouterBaseURL {
    static let defaultBaseURL = URL(string: "https://openrouter.ai/api/v1")!

    static func baseURL(for configuration: AccountConfiguration) throws -> URL {
        try ProviderBaseURL.resolve(configuration.baseURL, fallback: defaultBaseURL)
    }

    static func usageURL(for configuration: AccountConfiguration) throws -> URL {
        try endpoint("/credits", configuration: configuration, name: String(localized: "用量"))
    }

    static func modelsURL(for configuration: AccountConfiguration) throws -> URL {
        try endpoint("/models", configuration: configuration, name: String(localized: "模型列表"))
    }

    private static func endpoint(
        _ path: String,
        configuration: AccountConfiguration,
        name: String
    ) throws -> URL {
        guard let url = ProviderBaseURL.endpoint(base: try baseURL(for: configuration), path: path) else {
            throw UsageError(.unavailable, String(localized: "OpenRouter \(name)地址无效"))
        }
        return url
    }
}
