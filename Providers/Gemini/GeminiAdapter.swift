import Foundation

struct GeminiAdapter: ProviderAdapter {
    let provider: ProviderID = .gemini

    private static let loadURL = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:loadCodeAssist")!
    private static let quotaURL = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota")!

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        let headers: [String: String]
        switch credential.kind {
        case .oauthJSON:
            guard let token = credential.accessToken else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Gemini OAuth 访问令牌"))
            }
            headers = ["Authorization": "Bearer \(token)"]
        case .apiKey:
            guard let key = credential.apiKey else {
                throw UsageError(.invalidCredential, String(localized: "缺少 Gemini API Key"))
            }
            // Code Assist 配额通常要 Google 登录；这里仍按 API Key 尝试，失败会给出明确提示。
            headers = ["X-Goog-Api-Key": key]
        }

        var project: String?
        if let loaded = try? await loadProject(headers: headers) {
            project = loaded
        }

        var body: [String: Any] = [:]
        if let project, !project.isEmpty { body["project"] = project }

        let response = try await HTTPClient.post(
            Self.quotaURL,
            headers: headers.merging(["Content-Type": "application/json"]) { $1 },
            body: ProviderBody.json(body),
            timeout: 15
        )
        if response.statusCode == 401 || response.statusCode == 403, credential.kind == .apiKey {
            throw UsageError(.invalidCredential, String(localized: "Gemini API Key 无法读取 Code Assist 配额，请改用 Google 登录凭证（oauth_creds.json）"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func loadProject(headers: [String: String]) async throws -> String? {
        let response = try await HTTPClient.post(
            Self.loadURL,
            headers: headers.merging(["Content-Type": "application/json"]) { $1 },
            body: ProviderBody.json(["metadata": ["pluginType": "GEMINI"]]),
            timeout: 10
        )
        guard (200..<300).contains(response.statusCode),
              let root = response.jsonObject as? [String: Any]
        else { return nil }
        return JSONValue.string(root["cloudaicompanionProject"])
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard var root = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "Gemini 返回了无法解析的数据"))
        }
        if let quota = root["quota"] as? [String: Any] {
            root = quota
        }
        guard let buckets = root["buckets"] as? [[String: Any]], !buckets.isEmpty else {
            throw UsageError(.parsing, String(localized: "Gemini 没有返回配额桶"))
        }

        // 同一 tier 的多个模型共享额度，取最低剩余并合成一行。
        struct TierRow {
            var model: String
            var fraction: Double
            var reset: Date?
            var tier: String?
        }
        var best: [String: TierRow] = [:]
        for bucket in buckets {
            guard let model = JSONValue.string(bucket["modelId"]),
                  let fraction = JSONValue.double(bucket["remainingFraction"])
            else { continue }
            let tier = geminiTier(model)
            let key = tier ?? model
            let reset = DateParsing.iso8601(bucket["resetTime"])
            if let existing = best[key] {
                if fraction < existing.fraction || (fraction == existing.fraction && model < existing.model) {
                    best[key] = TierRow(model: model, fraction: fraction, reset: reset, tier: tier)
                }
            } else {
                best[key] = TierRow(model: model, fraction: fraction, reset: reset, tier: tier)
            }
        }

        let sorted = best.values.sorted { lhs, rhs in
            if lhs.fraction != rhs.fraction { return lhs.fraction < rhs.fraction }
            return lhs.model < rhs.model
        }
        guard !sorted.isEmpty else {
            throw UsageError(.parsing, String(localized: "Gemini 配额桶里没有有效模型"))
        }

        let windows = sorted.map { row -> QuotaWindow in
            QuotaWindow(
                id: "gemini_\(row.model)",
                kind: .model,
                title: row.tier ?? row.model,
                usedPercent: max(0, min(100, (1 - row.fraction) * 100)),
                resetAt: row.reset,
                windowSeconds: nil,
                detail: row.model
            )
        }

        return ProviderUsage(windows: windows, balance: nil, plan: "Code Assist", notes: [])
    }

    private func geminiTier(_ model: String) -> String? {
        let lowered = model.lowercased()
        if lowered.contains("flash-lite") { return "Flash Lite" }
        if lowered.contains("flash") { return "Flash" }
        if lowered.contains("pro") { return "Pro" }
        return nil
    }
}
