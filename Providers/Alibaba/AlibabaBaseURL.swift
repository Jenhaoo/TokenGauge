import Foundation

/// 阿里百炼的接入地址。
///
/// 官方默认下用量与控制台同域（`bailian.console.aliyun.com` / `modelstudio.console.alibabacloud.com`），
/// 模型列表走 DashScope 兼容网关（`dashscope.aliyuncs.com` / `dashscope-intl.aliyuncs.com`）。
/// 账号设置 Base URL 覆盖后，两类请求都改用该地址 + 各自原路径。
enum AlibabaBaseURL {
    static func defaultUsageBaseURL(region: String?) -> URL {
        let host = region == "cn"
            ? "bailian.console.aliyun.com"
            : "modelstudio.console.alibabacloud.com"
        return URL(string: "https://\(host)")!
    }

    static func defaultModelsBaseURL(region: String?) -> URL {
        let host = region == "cn"
            ? "dashscope.aliyuncs.com"
            : "dashscope-intl.aliyuncs.com"
        return URL(string: "https://\(host)")!
    }

    static func usageURL(for configuration: AccountConfiguration) throws -> URL {
        let base = try ProviderBaseURL.resolve(
            configuration.baseURL,
            fallback: defaultUsageBaseURL(region: configuration.region)
        )
        guard let endpoint = ProviderBaseURL.endpoint(base: base, path: "/data/api.json"),
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        else {
            throw UsageError(.unavailable, String(localized: "阿里百炼用量地址无效"))
        }
        components.queryItems = queryItems(region: configuration.region)
        guard let url = components.url else {
            throw UsageError(.unavailable, String(localized: "阿里百炼用量地址无效"))
        }
        return url
    }

    static func modelsURL(for configuration: AccountConfiguration) throws -> URL {
        let base = try ProviderBaseURL.resolve(
            configuration.baseURL,
            fallback: defaultModelsBaseURL(region: configuration.region)
        )
        guard let url = ProviderBaseURL.endpoint(base: base, path: "/compatible-mode/v1/models") else {
            throw UsageError(.unavailable, String(localized: "阿里百炼模型列表地址无效"))
        }
        return url
    }

    private static func queryItems(region: String?) -> [URLQueryItem] {
        let isChina = region == "cn"
        return [
            URLQueryItem(name: "action", value: "zeldaEasy.broadscope-bailian.codingPlan.queryCodingPlanInstanceInfoV2"),
            URLQueryItem(name: "product", value: "broadscope-bailian"),
            URLQueryItem(name: "api", value: "queryCodingPlanInstanceInfoV2"),
            URLQueryItem(name: "currentRegionId", value: isChina ? "cn-beijing" : "ap-southeast-1")
        ]
    }
}
