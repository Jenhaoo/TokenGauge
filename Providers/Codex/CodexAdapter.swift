import Foundation

struct CodexAdapter: ProviderAdapter {
    let provider: ProviderID = .codex

    private static let usageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    private static let tokenURL = URL(string: "https://auth.openai.com/oauth/token")!
    private static let clientID = "app_EMoamEEZ73f0CkXaXp7hrann"

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard var token = credential.accessToken else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Codex OAuth 访问令牌"))
        }
        var refreshed: CredentialRecord?

        do {
            let response = try await requestUsage(token: token, accountID: credential.externalAccountID)
            return ProviderFetchResult(
                usage: try parse(response, credential: refreshed ?? credential),
                refreshedCredential: refreshed
            )
        } catch let error as UsageError where error.kind == .invalidCredential {
            guard let refreshToken = credential.refreshToken else { throw error }
            let result = try await refresh(refreshToken)
            token = result.accessToken
            refreshed = updated(credential, result)
            let response = try await requestUsage(token: token, accountID: refreshed?.externalAccountID ?? credential.externalAccountID)
            return ProviderFetchResult(
                usage: try parse(response, credential: refreshed ?? credential),
                refreshedCredential: refreshed
            )
        }
    }

    private func requestUsage(token: String, accountID: String?) async throws -> HTTPResponse {
        var headers = [
            "Authorization": "Bearer \(token)",
            "Accept": "application/json",
            "User-Agent": "OpenUsage"
        ]
        if let accountID { headers["ChatGPT-Account-Id"] = accountID }
        let response = try await HTTPClient.get(Self.usageURL, headers: headers, timeout: 15)
        try HTTPClient.ensureSuccess(response, provider: provider)
        return response
    }

    private func refresh(_ refreshToken: String) async throws -> OAuthRefresher.Refreshed {
        try await OAuthRefresher.refresh(
            tokenURL: Self.tokenURL,
            clientID: Self.clientID,
            refreshToken: refreshToken,
            bodyFormat: .form
        )
    }

    private func updated(_ credential: CredentialRecord, _ result: OAuthRefresher.Refreshed) -> CredentialRecord {
        var next = credential
        next.accessToken = result.accessToken
        next.refreshToken = result.refreshToken ?? credential.refreshToken
        next.idToken = result.idToken ?? credential.idToken
        next.expiresAt = result.expiresAt
        return next
    }

    private func parse(_ response: HTTPResponse, credential: CredentialRecord) throws -> ProviderUsage {
        let root = try HTTPClient.jsonObject(response, provider: provider)
        var windows: [QuotaWindow] = []
        let rateLimit = root["rate_limit"] as? [String: Any] ?? [:]

        func addWindow(id: String, title: String, object: Any?) {
            guard let object = object as? [String: Any],
                  let used = JSONValue.double(object["used_percent"])
            else { return }
            let seconds = JSONValue.double(object["limit_window_seconds"])
            let kind: QuotaWindow.Kind
            let resolvedTitle: String
            if let seconds, seconds >= 6.5 * 86400 {
                kind = .weekly
                resolvedTitle = String(localized: "每周窗口")
            } else {
                kind = .session
                resolvedTitle = String(localized: "5 小时窗口")
            }
            var resetAt = DateParsing.epoch(object["reset_at"])
            if resetAt == nil, let after = JSONValue.double(object["reset_after_seconds"]) {
                resetAt = Date.now.addingTimeInterval(after)
            }
            windows.append(
                QuotaWindow(
                    id: id,
                    kind: kind,
                    title: seconds == nil ? title : resolvedTitle,
                    usedPercent: used,
                    resetAt: resetAt,
                    windowSeconds: seconds,
                    detail: windowDetail(seconds),
                    isOverLimit: used >= 100
                )
            )
        }

        addWindow(id: "primary", title: String(localized: "5 小时窗口"), object: rateLimit["primary_window"])
        addWindow(id: "secondary", title: String(localized: "每周窗口"), object: rateLimit["secondary_window"])

        var notes: [UsageNote] = []
        if let credits = root["credits"] as? [String: Any] {
            if (credits["unlimited"] as? Bool) == true {
                notes.append(UsageNote(label: String(localized: "积分"), value: String(localized: "无限")))
            } else if (credits["has_credits"] as? Bool) == true,
                      let balance = JSONValue.int(credits["balance"]) {
                notes.append(UsageNote(label: String(localized: "积分"), value: "\(balance)"))
            }
        }
        if let resetCredits = root["rate_limit_reset_credits"] as? [String: Any],
           let resets = JSONValue.int(resetCredits["available_count"]) {
            notes.append(UsageNote(label: String(localized: "可用重置次数"), value: "\(resets)"))
        }

        if windows.isEmpty {
            if JSONValue.string(root["plan_type"])?.lowercased() == "free" {
                windows.append(
                    QuotaWindow(id: "free", kind: .session, title: String(localized: "免费计划"), usedPercent: 0, detail: String(localized: "尚未产生额度窗口"))
                )
            } else {
                throw UsageError(.parsing, String(localized: "Codex 尚未返回额度窗口，先在 Codex 里发起一次请求再刷新"))
            }
        }

        return ProviderUsage(
            windows: windows,
            balance: nil,
            plan: planName(JSONValue.string(root["plan_type"]) ?? credential.planHint),
            notes: notes
        )
    }

    private func windowDetail(_ seconds: Double?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        if seconds >= 86400 { return String(localized: "窗口 \(Int((seconds / 86400).rounded())) 天") }
        return String(localized: "窗口 \(Int((seconds / 3600).rounded())) 小时")
    }

    private func planName(_ hint: String?) -> String? {
        guard let hint else { return nil }
        return switch hint.lowercased() {
        case "plus": "Plus"
        case "pro": "Pro"
        case "team": "Team"
        case "free": "Free"
        default: hint.uppercased()
        }
    }
}
