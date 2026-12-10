import Foundation

struct OpenRouterAdapter: ProviderAdapter {
    let provider: ProviderID = .openrouter

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少 OpenRouter Management Key"))
        }
        let response = try await HTTPClient.get(
            OpenRouterBaseURL.usageURL(for: account.configuration),
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        if response.statusCode == 403 {
            throw UsageError(.invalidCredential, String(localized: "OpenRouter 只向 Management Key 显示余额；普通 API Key 会被拒绝（403）"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let root = response.jsonObject as? [String: Any],
              let data = root["data"] as? [String: Any]
        else {
            throw UsageError(.parsing, String(localized: "OpenRouter 响应里没有 credits 数据"))
        }
        guard let totalCredits = decimal(data["total_credits"]),
              let totalUsage = decimal(data["total_usage"])
        else {
            throw UsageError(.parsing, String(localized: "OpenRouter 的额度字段格式异常"))
        }
        let remaining = totalCredits - totalUsage
        return ProviderUsage(
            windows: [],
            balance: Balance(
                amount: remaining,
                currency: "USD",
                paid: nil,
                granted: nil,
                used: totalUsage,
                total: totalCredits
            ),
            plan: nil,
            notes: [
                UsageNote(label: String(localized: "累计充值"), value: format(totalCredits)),
                UsageNote(label: String(localized: "累计使用"), value: format(totalUsage))
            ]
        )
    }

    private func decimal(_ value: Any?) -> Decimal? {
        if let text = value as? String { return Decimal(string: text) }
        if let number = value as? NSNumber { return Decimal(string: number.stringValue) }
        return nil
    }

    private func format(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: value as NSDecimalNumber) ?? "$\(value)"
    }
}
