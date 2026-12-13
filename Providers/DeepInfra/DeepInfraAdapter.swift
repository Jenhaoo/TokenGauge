import Foundation

/// DeepInfra：预付费余额型供应商。余额来自 `GET /v1/me?checklist=true` 的 `checklist`。
struct DeepInfraAdapter: ProviderAdapter {
    let provider: ProviderID = .deepinfra

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey, !key.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "缺少 DeepInfra API Key"))
        }
        let response = try await HTTPClient.get(
            DeepInfraBaseURL.usageURL(for: account.configuration),
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        return ProviderFetchResult(usage: try Self.usage(from: response))
    }

    // MARK: - 解析（供单元测试直接调用）

    static func usage(from response: HTTPResponse) throws -> ProviderUsage {
        switch response.statusCode {
        case 200..<300:
            break
        case 401:
            throw UsageError(.invalidCredential, String(localized: "DeepInfra API Key 无效（HTTP 401）"))
        case 403:
            throw UsageError(.invalidCredential, String(localized: "DeepInfra API Key 缺少 account:read 权限（HTTP 403）"))
        default:
            try HTTPClient.ensureSuccess(response, provider: .deepinfra)
        }

        guard let root = response.jsonObject as? [String: Any],
              let checklist = root["checklist"] as? [String: Any]
        else {
            throw UsageError(.parsing, String(localized: "DeepInfra 响应里没有 checklist 余额信息"))
        }
        guard let stripeBalance = JSONValue.double(checklist["stripe_balance"]),
              stripeBalance.isFinite
        else {
            throw UsageError(.parsing, String(localized: "DeepInfra 余额字段格式异常"))
        }

        // 官方文档：stripe_balance 为负表示可用资金，为正表示欠款。
        // 因此取相反数作为可用余额展示；recent 是最近一张账单之后的未结用量，
        // 文档没有说明它已计入 stripe_balance，这里只作为附加信息，不重复扣减。
        let available = decimal(-stripeBalance)

        var notes: [UsageNote] = []
        if let recent = JSONValue.double(checklist["recent"]), recent.isFinite {
            notes.append(
                UsageNote(
                    label: String(localized: "本期已用"),
                    value: Format.money(decimal(recent), currency: "USD")
                )
            )
        }
        if let scoped = checklist["scoped_credits"] as? [[String: Any]] {
            let remainingCents = scoped.reduce(0.0) { total, credit in
                guard (credit["expired"] as? Bool) != true else { return total }
                return total + (JSONValue.double(credit["remaining_cents"]) ?? 0)
            }
            if remainingCents > 0 {
                notes.append(
                    UsageNote(
                        label: String(localized: "限定额度"),
                        value: Format.money(decimal(remainingCents / 100), currency: "USD")
                    )
                )
            }
        }
        if (checklist["suspended"] as? Bool) == true {
            notes.append(
                UsageNote(label: String(localized: "账户状态"), value: String(localized: "已暂停"))
            )
        }

        return ProviderUsage(
            windows: [],
            balance: Balance(
                amount: available,
                currency: "USD",
                paid: nil,
                granted: nil,
                used: nil,
                total: nil
            ),
            plan: nil,
            notes: notes
        )
    }

    private static func decimal(_ value: Double) -> Decimal {
        Decimal(string: String(value)) ?? Decimal(value)
    }
}
