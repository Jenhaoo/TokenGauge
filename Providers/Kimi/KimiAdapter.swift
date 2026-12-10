import Foundation

struct KimiAdapter: ProviderAdapter {
    let provider: ProviderID = .kimi

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let token = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Kimi 会话令牌"))
        }
        let site = account.configuration.region == "international" ? "www.kimi.ai" : "www.kimi.com"
        guard let url = URL(string: "https://\(site)/apiv2/kimi.gateway.billing.v1.BillingService/GetUsages") else {
            throw UsageError(.unavailable, String(localized: "Kimi 地址无效"))
        }

        let response = try await HTTPClient.post(
            url,
            headers: [
                "Content-Type": "application/json",
                "Authorization": "Bearer \(token)",
                "Cookie": "kimi-auth=\(token)",
                "Origin": "https://\(site)",
                "Referer": "https://\(site)/code/console",
                "Accept": "*/*",
                "Accept-Language": "zh-CN,zh;q=0.9",
                "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 27_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Mobile/15E148 Safari/604.1",
                "connect-protocol-version": "1",
                "x-language": "zh-CN",
                "x-msh-platform": "web",
                "r-timezone": TimeZone.current.identifier
            ],
            body: ProviderBody.json(["scope": ["FEATURE_CODING"]]),
            timeout: 20
        )
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageError(.invalidCredential, String(localized: "Kimi 拒绝了该令牌，请确认区域与登录站点一致并重新复制 kimi-auth"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let root = response.jsonObject as? [String: Any],
              let usages = root["usages"] as? [[String: Any]]
        else {
            throw UsageError(.parsing, String(localized: "Kimi 响应里没有 usages"))
        }
        guard let coding = usages.first(where: { JSONValue.string($0["scope"]) == "FEATURE_CODING" }),
              let detail = coding["detail"] as? [String: Any]
        else {
            throw UsageError(.parsing, String(localized: "Kimi 响应缺少 FEATURE_CODING 额度"))
        }

        let tier = planTier(JSONValue.int(detail["limit"]))
        var windows: [QuotaWindow] = []

        if let planWindow = window(from: detail, id: "plan", title: tier ?? String(localized: "套餐额度"), kind: tier == nil ? .time : .weekly) {
            windows.append(planWindow)
        }
        if let limits = coding["limits"] as? [[String: Any]] {
            for (index, limit) in limits.enumerated() {
                guard let windowInfo = limit["window"] as? [String: Any],
                      let limitDetail = limit["detail"] as? [String: Any]
                else { continue }
                let seconds = windowSeconds(windowInfo)
                let isSession = seconds == 18000
                let title: String
                if isSession {
                    title = String(localized: "5 小时窗口")
                } else if let seconds {
                    let total = Int(seconds)
                    title = total % 3600 == 0 ? String(localized: "\(total / 3600) 小时限额") : String(localized: "\(total / 60) 分钟限额")
                } else {
                    title = String(localized: "速率限额")
                }
                if let quota = window(
                    from: limitDetail,
                    id: "limit_\(index)",
                    title: title,
                    kind: isSession ? .session : .time,
                    windowSeconds: seconds
                ) {
                    windows.append(quota)
                }
            }
        }

        guard !windows.isEmpty else {
            throw UsageError(.parsing, String(localized: "Kimi 没有返回可用的额度窗口"))
        }

        return ProviderUsage(windows: windows, balance: nil, plan: tier, notes: [])
    }

    private func window(
        from detail: [String: Any],
        id: String,
        title: String,
        kind: QuotaWindow.Kind,
        windowSeconds: TimeInterval? = nil
    ) -> QuotaWindow? {
        guard let limit = JSONValue.int(detail["limit"]), limit > 0 else { return nil }
        var used = JSONValue.int(detail["used"])
        let remaining = JSONValue.int(detail["remaining"])
        if used == nil, let remaining { used = max(0, limit - remaining) }
        guard let used else { return nil }
        let percent = min(100, max(0, Double(used) / Double(limit) * 100))
        return QuotaWindow(
            id: id,
            kind: kind,
            title: title,
            usedPercent: percent,
            resetAt: DateParsing.iso8601(detail["resetTime"]),
            windowSeconds: windowSeconds,
            detail: String(localized: "\(used) / \(limit) 次请求"),
            isOverLimit: percent >= 100
        )
    }

    private func windowSeconds(_ window: [String: Any]) -> TimeInterval? {
        guard let duration = JSONValue.int(window["duration"]) else { return nil }
        let unit = JSONValue.string(window["timeUnit"]) ?? ""
        let multiplier: Int
        switch unit {
        case "TIME_UNIT_SECOND": multiplier = 1
        case "TIME_UNIT_MINUTE": multiplier = 60
        case "TIME_UNIT_HOUR": multiplier = 3600
        case "TIME_UNIT_DAY": multiplier = 86400
        default: return nil
        }
        return TimeInterval(duration * multiplier)
    }

    private func planTier(_ limit: Int?) -> String? {
        switch limit {
        case 1024: "Andante"
        case 2048: "Moderato"
        case 7168: "Allegretto"
        default: nil
        }
    }
}
