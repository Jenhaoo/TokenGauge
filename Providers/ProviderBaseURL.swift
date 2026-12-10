import Foundation

/// 现有 API Key 供应商的 Base URL 覆盖规范化。
///
/// 与 `NewAPIBaseURL` 不同：这里保留路径里的 `/v1`（OpenRouter 的官方基址本身以 `/api/v1` 结尾），
/// 只去掉首尾空白、要求 http(s) 与 host、丢弃 query/fragment，并去掉结尾斜杠。
enum ProviderBaseURL {
    static func normalize(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw UsageError(.unavailable, String(localized: "Base URL 不能为空"))
        }
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty
        else {
            throw UsageError(.unavailable, String(localized: "Base URL 必须是 http(s) 地址，例如 https://api.example.com"))
        }

        components.scheme = scheme
        components.query = nil
        components.fragment = nil

        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path

        guard let url = components.url else {
            throw UsageError(.unavailable, String(localized: "Base URL 无法解析，请检查后重试"))
        }
        return url
    }

    /// 覆盖为空（或只有空白）时回落到供应商官方默认基址。
    static func resolve(_ stored: String?, fallback: URL) throws -> URL {
        guard let stored,
              !stored.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return fallback }
        return try normalize(stored)
    }

    /// 在基址后拼接固定路径，保留基址可能自带的子路径。
    static func endpoint(base: URL, path: String) -> URL? {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var basePath = components.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        let suffix = path.hasPrefix("/") ? path : "/" + path
        components.path = basePath + suffix
        return components.url
    }
}
