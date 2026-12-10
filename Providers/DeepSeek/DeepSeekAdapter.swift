import Foundation

struct DeepSeekAdapter: ProviderAdapter {
    let provider: ProviderID = .deepseek

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 DeepSeek API Key"))
        }
        let response = try await HTTPClient.get(
            DeepSeekBaseURL.usageURL(for: account.configuration),
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageError(.invalidCredential, String(localized: "DeepSeek 拒绝了该 API Key，新密钥可能需要一点时间生效"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let root = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "DeepSeek 返回了无法解析的余额数据"))
        }
        if (root["is_available"] as? Bool) == false {
            throw UsageError(.unavailable, String(localized: "DeepSeek 报告该余额不可用于 API 调用"))
        }
        guard let infos = root["balance_infos"] as? [[String: Any]], !infos.isEmpty else {
            throw UsageError(.parsing, String(localized: "DeepSeek 响应里没有余额信息"))
        }

        // 优先展示有余额的币种；多个有余额时按币种代码排序。
        let funded = infos.filter { entry in
            guard let text = entry["total_balance"] as? String,
                  let value = Decimal(string: text)
            else { return false }
            return value > 0
        }
        let pool = funded.isEmpty ? infos : funded
        guard let chosen = pool.min(by: { (JSONValue.string($0["currency"]) ?? "") < (JSONValue.string($1["currency"]) ?? "") }),
              let currency = JSONValue.string(chosen["currency"]),
              let totalText = chosen["total_balance"] as? String,
              let total = Decimal(string: totalText)
        else {
            throw UsageError(.parsing, String(localized: "DeepSeek 余额字段格式异常"))
        }

        let paid = decimal(chosen["topped_up_balance"])
        let granted = decimal(chosen["granted_balance"])
        return ProviderUsage(
            windows: [],
            balance: Balance(
                amount: total,
                currency: currency,
                paid: paid,
                granted: granted,
                used: nil,
                total: nil
            ),
            plan: nil,
            notes: [UsageNote(label: String(localized: "计费方式"), value: String(localized: "按量付费"))]
        )
    }

    private func decimal(_ value: Any?) -> Decimal? {
        if let text = value as? String { return Decimal(string: text) }
        if let number = value as? NSNumber { return Decimal(string: number.stringValue) }
        return nil
    }
}
