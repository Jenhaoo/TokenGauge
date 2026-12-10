import Foundation

/// DeepSeek 的接入地址：官方默认 `https://api.deepseek.com`，账号可覆盖为自建镜像/代理。
enum DeepSeekBaseURL {
    static let defaultBaseURL = URL(string: "https://api.deepseek.com")!

    static func baseURL(for configuration: AccountConfiguration) throws -> URL {
        try ProviderBaseURL.resolve(configuration.baseURL, fallback: defaultBaseURL)
    }

    static func usageURL(for configuration: AccountConfiguration) throws -> URL {
        try endpoint("/user/balance", configuration: configuration, name: String(localized: "用量"))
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
            throw UsageError(.unavailable, String(localized: "DeepSeek \(name)地址无效"))
        }
        return url
    }
}
