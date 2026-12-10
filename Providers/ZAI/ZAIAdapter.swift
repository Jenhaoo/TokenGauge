import Foundation

struct ZAIAdapter: ProviderAdapter {
    let provider: ProviderID = .zai

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 Z.ai API Key"))
        }
        let response = try await HTTPClient.get(
            ZAIBaseURL.usageURL(for: account.configuration),
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept-Language": "zh-CN,zh",
                "Content-Type": "application/json"
            ],
            timeout: 15
        )
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageError(.invalidCredential, String(localized: "Z.ai 拒绝了该 API Key，请检查平台与密钥是否匹配"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let root = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "Z.ai 返回了无法解析的配额数据"))
        }
        let data = root["data"] as? [String: Any]
        guard let limits = data?["limits"] as? [[String: Any]], !limits.isEmpty else {
            throw UsageError(.parsing, String(localized: "Z.ai 没有返回额度限制"))
        }

        var windows: [QuotaWindow] = []
        for (index, entry) in limits.enumerated() {
            guard let type = JSONValue.string(entry["type"]),
                  let percentage = JSONValue.double(entry["percentage"])
            else { continue }
            let unit = JSONValue.int(entry["unit"])
            let resetAt = DateParsing.epoch(entry["nextResetTime"])

            switch type {
            case "TIME_LIMIT":
                windows.append(
                    QuotaWindow(
                        id: "mcp_\(index)",
                        kind: .time,
                        title: String(localized: "MCP 工具"),
                        usedPercent: percentage,
                        resetAt: resetAt,
                        windowSeconds: nil,
                        detail: String(localized: "工具调用额度")
                    )
                )
            case "TOKENS_LIMIT", "CREDIT_LIMIT":
                let kind: QuotaWindow.Kind
                let title: String
                let seconds: TimeInterval?
                switch unit {
                case 3, nil:
                    kind = .session
                    title = String(localized: "5 小时窗口")
                    seconds = 5 * 3600
                case 6:
                    kind = .weekly
                    title = String(localized: "每周窗口")
                    seconds = 7 * 86400
                case 7:
                    kind = .monthly
                    title = String(localized: "每月窗口")
                    seconds = 30 * 86400
                default:
                    kind = .model
                    let unitText = unit.map(String.init) ?? "?"
                    title = type == "TOKENS_LIMIT" ? String(localized: "Token 额度 \(unitText)") : String(localized: "积分额度 \(unitText)")
                    seconds = nil
                }
                windows.append(
                    QuotaWindow(
                        id: "zai_\(type)_\(index)",
                        kind: kind,
                        title: title,
                        usedPercent: percentage,
                        resetAt: resetAt,
                        windowSeconds: seconds,
                        detail: type == "CREDIT_LIMIT" ? String(localized: "按积分计算") : String(localized: "按 Token 计算")
                    )
                )
            default:
                continue
            }
        }

        guard !windows.isEmpty else {
            throw UsageError(.parsing, String(localized: "Z.ai 没有可识别的额度类型"))
        }
        return ProviderUsage(windows: windows, balance: nil, plan: "GLM Coding Plan", notes: [])
    }
}
