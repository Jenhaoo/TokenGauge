import Foundation

struct OpenCodeGoAdapter: ProviderAdapter {
    let provider: ProviderID = .opencodeGo

    private static let usageURL = URL(string: "https://opencode.ai/zen/go/v1/usage")!

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 OpenCode Zen API Key"))
        }
        let response = try await HTTPClient.get(
            Self.usageURL,
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 15
        )
        if response.statusCode == 401 {
            throw UsageError(.invalidCredential, String(localized: "OpenCode 拒绝了该密钥，请重新运行 opencode auth login 并选择 OpenCode Zen"))
        }
        if response.statusCode == 403 {
            throw UsageError(.unavailable, String(localized: "该密钥没有 OpenCode Go 订阅"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let root = response.jsonObject as? [String: Any],
              let usage = root["usage"] as? [String: Any]
        else {
            throw UsageError(.parsing, String(localized: "OpenCode Go 响应里没有 usage"))
        }

        let definitions: [(String, String, QuotaWindow.Kind, TimeInterval)] = [
            ("rolling", String(localized: "5 小时窗口"), .session, 5 * 3600),
            ("weekly", String(localized: "每周窗口"), .weekly, 7 * 86400),
            ("monthly", String(localized: "每月窗口"), .monthly, 30 * 86400)
        ]

        var windows: [QuotaWindow] = []
        for (key, title, kind, seconds) in definitions {
            guard let entry = usage[key] as? [String: Any],
                  let percent = JSONValue.double(entry["percent"])
            else { continue }
            let isLimited = JSONValue.string(entry["status"]) == "rate-limited"
            windows.append(
                QuotaWindow(
                    id: "opencode_\(key)",
                    kind: kind,
                    title: title,
                    usedPercent: isLimited ? 100 : min(100, max(0, percent)),
                    resetAt: DateParsing.iso8601(entry["resetsAt"]),
                    windowSeconds: seconds,
                    detail: isLimited ? String(localized: "已触发限流") : nil,
                    isOverLimit: isLimited || percent >= 100
                )
            )
        }

        guard !windows.isEmpty else {
            throw UsageError(.parsing, String(localized: "OpenCode Go 没有返回可用的额度窗口"))
        }
        return ProviderUsage(windows: windows, balance: nil, plan: "OpenCode Go", notes: [])
    }
}
