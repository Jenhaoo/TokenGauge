import Foundation

struct ClaudeAdapter: ProviderAdapter {
    let provider: ProviderID = .claude

    private static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage?cedar_ember=1")!
    private static let tokenURL = URL(string: "https://platform.claude.com/v1/oauth/token")!
    private static let clientID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
    private static let scope = "user:profile user:inference user:sessions:claude_code"

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard var token = credential.accessToken else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Claude OAuth 访问令牌"))
        }
        var refreshed: CredentialRecord?

        if credential.isExpiringSoon, let refreshToken = credential.refreshToken {
            let result = try await refresh(refreshToken)
            token = result.accessToken
            refreshed = updated(credential, result)
        }

        do {
            let response = try await requestUsage(token: token)
            return ProviderFetchResult(
                usage: try parse(response, credential: refreshed ?? credential),
                refreshedCredential: refreshed
            )
        } catch let error as UsageError where error.kind == .invalidCredential {
            guard let refreshToken = credential.refreshToken else { throw error }
            let result = try await refresh(refreshToken)
            refreshed = updated(credential, result)
            let response = try await requestUsage(token: result.accessToken)
            return ProviderFetchResult(
                usage: try parse(response, credential: refreshed ?? credential),
                refreshedCredential: refreshed
            )
        }
    }

    private func requestUsage(token: String) async throws -> HTTPResponse {
        let response = try await HTTPClient.get(
            Self.usageURL,
            headers: [
                "Authorization": "Bearer \(token)",
                "Accept": "application/json",
                "Content-Type": "application/json",
                "anthropic-beta": "oauth-2025-04-20",
                "User-Agent": "claude-cli/2.1.311 (external, cli)"
            ],
            timeout: 15
        )
        try HTTPClient.ensureSuccess(response, provider: provider)
        return response
    }

    private func refresh(_ refreshToken: String) async throws -> OAuthRefresher.Refreshed {
        try await OAuthRefresher.refresh(
            tokenURL: Self.tokenURL,
            clientID: Self.clientID,
            refreshToken: refreshToken,
            scope: Self.scope,
            bodyFormat: .json
        )
    }

    private func updated(_ credential: CredentialRecord, _ result: OAuthRefresher.Refreshed) -> CredentialRecord {
        var next = credential
        next.accessToken = result.accessToken
        next.refreshToken = result.refreshToken ?? credential.refreshToken
        next.expiresAt = result.expiresAt
        return next
    }

    private func parse(_ response: HTTPResponse, credential: CredentialRecord) throws -> ProviderUsage {
        let root = try HTTPClient.jsonObject(response, provider: provider)
        var windows: [QuotaWindow] = []

        func addWindow(id: String, kind: QuotaWindow.Kind, title: String?, object: Any?) {
            guard let object = object as? [String: Any],
                  let used = JSONValue.double(object["utilization"])
            else { return }
            windows.append(
                QuotaWindow(
                    id: id,
                    kind: kind,
                    title: title,
                    usedPercent: used,
                    resetAt: DateParsing.iso8601(object["resets_at"]),
                    windowSeconds: kind == .session ? 5 * 3600 : 7 * 86400,
                    detail: nil,
                    isOverLimit: used >= 100
                )
            )
        }

        addWindow(id: "five_hour", kind: .session, title: String(localized: "5 小时窗口"), object: root["five_hour"])
        addWindow(id: "seven_day", kind: .weekly, title: String(localized: "每周窗口"), object: root["seven_day"])
        if let opus = root["seven_day_opus"] as? [String: Any], JSONValue.double(opus["utilization"]) != nil {
            addWindow(id: "seven_day_opus", kind: .model, title: String(localized: "Opus 每周"), object: opus)
        }
        if let sonnet = root["seven_day_sonnet"] as? [String: Any], JSONValue.double(sonnet["utilization"]) != nil {
            addWindow(id: "seven_day_sonnet", kind: .model, title: String(localized: "Sonnet 每周"), object: sonnet)
        }
        if let limits = root["limits"] as? [[String: Any]] {
            for (index, limit) in limits.enumerated()
            where JSONValue.string(limit["kind"]) == "weekly_scoped" {
                guard let used = JSONValue.double(limit["percent"]) else { continue }
                let scope = limit["scope"] as? [String: Any]
                let model = scope?["model"] as? [String: Any]
                let name = JSONValue.string(model?["display_name"]) ?? String(localized: "模型")
                windows.append(
                    QuotaWindow(
                        id: "weekly_scoped_\(index)",
                        kind: .model,
                        title: String(localized: "\(name) 每周"),
                        usedPercent: used,
                        resetAt: DateParsing.iso8601(limit["resets_at"]),
                        windowSeconds: 7 * 86400,
                        detail: String(localized: "按模型统计"),
                        isOverLimit: used >= 100
                    )
                )
            }
        }

        guard !windows.isEmpty else {
            throw UsageError(.parsing, String(localized: "Claude 额度响应里没有可用的窗口"))
        }

        return ProviderUsage(
            windows: windows,
            balance: nil,
            plan: planName(credential.planHint),
            notes: []
        )
    }

    private func planName(_ hint: String?) -> String? {
        guard let hint else { return nil }
        return switch hint.lowercased() {
        case "claude_max", "max": "Max"
        case "claude_pro", "pro": "Pro"
        case "claude_team", "team": "Team"
        case "claude_enterprise", "enterprise": "Enterprise"
        case "claude_api", "api": "API"
        default: hint.uppercased()
        }
    }
}
