import Foundation

/// Z.ai / 智谱的接入地址：默认主机随 region 变化，账号可覆盖为自建镜像/代理。
enum ZAIBaseURL {
    static func defaultBaseURL(region: String?) -> URL {
        let host: String
        switch region {
        case "zhipu": host = "open.bigmodel.cn"
        case "dev": host = "dev.bigmodel.cn"
        default: host = "api.z.ai"
        }
        return URL(string: "https://\(host)")!
    }

    static func baseURL(for configuration: AccountConfiguration) throws -> URL {
        try ProviderBaseURL.resolve(
            configuration.baseURL,
            fallback: defaultBaseURL(region: configuration.region)
        )
    }

    static func usageURL(for configuration: AccountConfiguration) throws -> URL {
        try endpoint("/api/monitor/usage/quota/limit", configuration: configuration, name: String(localized: "用量"))
    }

    static func modelsURL(for configuration: AccountConfiguration) throws -> URL {
        try endpoint("/api/paas/v4/models", configuration: configuration, name: String(localized: "模型列表"))
    }

    private static func endpoint(
        _ path: String,
        configuration: AccountConfiguration,
        name: String
    ) throws -> URL {
        guard let url = ProviderBaseURL.endpoint(base: try baseURL(for: configuration), path: path) else {
            throw UsageError(.unavailable, String(localized: "Z.ai \(name)地址无效"))
        }
        return url
    }
}
