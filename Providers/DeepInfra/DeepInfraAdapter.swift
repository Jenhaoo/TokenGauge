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

        // 文档：stripe_balance 为负表示可用资金，为正表示欠款；recent 是最近一张账单之后
        // 尚未出账的用量。可用余额 = 可用资金 − 未出账用量，因此这里计算 -(stripe_balance + recent)。
        // 若存在 scoped_credits，则直接使用未过期 remaining_cents 合计（单位：美分），
        // 两条路径互斥，避免把 recent 或限定额度重复扣减。
        let recent = JSONValue.double(checklist["recent"])
            .flatMap { $0.isFinite ? max(0, $0) : nil }
            .map { decimal($0) }
        let scoped = checklist["scoped_credits"] as? [[String: Any]] ?? []

        let available: Decimal
        var notes: [UsageNote] = []
        if !scoped.isEmpty {
            let remainingCents = scoped.reduce(0.0) { total, credit in
                guard (credit["expired"] as? Bool) != true else { return total }
                return total + (JSONValue.double(credit["remaining_cents"]) ?? 0)
            }
            available = decimal(remainingCents) / 100
            if remainingCents > 0 {
                notes.append(
                    UsageNote(label: String(localized: "余额来源"), value: String(localized: "限定额度"))
                )
            }
        } else {
            available = -(decimal(stripeBalance) + (recent ?? 0))
            if let recent {
                notes.append(
                    UsageNote(
                        label: String(localized: "本期已用（已从余额扣除）"),
                        value: Format.money(recent, currency: "USD")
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
