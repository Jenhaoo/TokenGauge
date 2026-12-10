import Foundation

/// New API 自建实例的 Base URL 规范化。
///
/// 用户可能粘贴站点根地址、带结尾斜杠，或误带 `/v1`；接口路径自身包含 `/v1`，
/// 因此这里统一去掉结尾斜杠与 `/v1`，只保留站点根地址（允许实例部署在子路径下）。
enum NewAPIBaseURL {
    static func normalize(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw UsageError(.unavailable, String(localized: "请填写 New API 实例的 Base URL"))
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
        if path.lowercased().hasSuffix("/v1") { path.removeLast(3) }
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path

        guard let url = components.url else {
            throw UsageError(.unavailable, String(localized: "Base URL 无法解析，请检查后重试"))
        }
        return url
    }

    static func resolve(_ stored: String?) throws -> URL {
        guard let stored, !stored.isEmpty else {
            throw UsageError(.unavailable, String(localized: "该 New API 账号缺少 Base URL，请删除后重新添加"))
        }
        return try normalize(stored)
    }
}
