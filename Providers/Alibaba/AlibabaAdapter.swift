import Foundation

struct AlibabaAdapter: ProviderAdapter {
    let provider: ProviderID = .alibaba

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey else {
            throw UsageError(.invalidCredential, String(localized: "缺少阿里云百炼 API Key"))
        }
        let commodity = account.configuration.region == "cn"
            ? "sfm_codingplan_public_cn"
            : "sfm_codingplan_public_intl"

        let body = ProviderBody.json([
            "queryCodingPlanInstanceInfoRequest": [
                "commodityCode": commodity
            ]
        ])
        let response = try await HTTPClient.post(
            AlibabaBaseURL.usageURL(for: account.configuration),
            headers: [
                "Content-Type": "application/json",
                "Accept": "application/json",
                "Authorization": "Bearer \(key)",
                "X-DashScope-API-Key": key
            ],
            body: body,
            timeout: 20
        )
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageError(.invalidCredential, String(localized: "阿里百炼拒绝了该 API Key，请确认区域与控制台一致"))
        }
        try HTTPClient.ensureSuccess(response, provider: provider)
        return ProviderFetchResult(usage: try parse(response))
    }

    private func parse(_ response: HTTPResponse) throws -> ProviderUsage {
        guard let raw = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "阿里百炼返回了无法解析的数据"))
        }
        let root = expanded(raw)

        let infos = (JSONValue.firstValue(for: ["codingPlanInstanceInfos", "coding_plan_instance_infos"], in: root) as? [[String: Any]]) ?? []
        let active = infos.first(where: { isActive($0) }) ?? infos.first

        let quotaObject = quotaInfo(in: active)
            ?? quotaInfo(in: root)
            ?? JSONValue.firstObject(
                containing: ["per5HourUsedQuota", "per5HourTotalQuota", "perWeekUsedQuota", "perMonthUsedQuota", "perBillMonthUsedQuota"],
                in: root
            )

        guard let quota = quotaObject else {
            throw UsageError(.parsing, String(localized: "阿里百炼响应里没有 Coding Plan 配额"))
        }

        var windows: [QuotaWindow] = []
        func add(
            kind: QuotaWindow.Kind,
            title: String,
            usedKeys: [String],
            totalKeys: [String],
            resetKeys: [String],
            seconds: TimeInterval?
        ) {
            guard let used = firstInt(usedKeys, in: quota),
                  let total = firstInt(totalKeys, in: quota),
                  total > 0
            else { return }
            let percent = min(100, max(0, Double(used) / Double(total) * 100))
            windows.append(
                QuotaWindow(
                    id: "alibaba_\(kind.rawValue)",
                    kind: kind,
                    title: title,
                    usedPercent: percent,
                    resetAt: firstDate(resetKeys, in: quota),
                    windowSeconds: seconds,
                    detail: "\(used) / \(total)",
                    isOverLimit: used >= total
                )
            )
        }

        add(
            kind: .session,
            title: String(localized: "5 小时窗口"),
            usedKeys: ["per5HourUsedQuota", "perFiveHourUsedQuota"],
            totalKeys: ["per5HourTotalQuota", "perFiveHourTotalQuota"],
            resetKeys: ["per5HourQuotaNextRefreshTime", "perFiveHourQuotaNextRefreshTime"],
            seconds: 5 * 3600
        )
        add(
            kind: .weekly,
            title: String(localized: "每周窗口"),
            usedKeys: ["perWeekUsedQuota"],
            totalKeys: ["perWeekTotalQuota"],
            resetKeys: ["perWeekQuotaNextRefreshTime"],
            seconds: 7 * 86400
        )
        add(
            kind: .monthly,
            title: String(localized: "每月窗口"),
            usedKeys: ["perBillMonthUsedQuota", "perMonthUsedQuota"],
            totalKeys: ["perBillMonthTotalQuota", "perMonthTotalQuota"],
            resetKeys: ["perBillMonthQuotaNextRefreshTime", "perMonthQuotaNextRefreshTime"],
            seconds: nil
        )

        guard !windows.isEmpty else {
            throw UsageError(.parsing, String(localized: "阿里百炼没有返回可用的配额窗口"))
        }

        let plan = planName(in: active) ?? planName(in: root)
        return ProviderUsage(windows: windows, balance: nil, plan: plan, notes: [])
    }

    // MARK: - 宽松解析

    private func expanded(_ value: [String: Any]) -> [String: Any] {
        var result = value
        for key in ["data", "DataV2", "successResponse", "success_response"] {
            if let nested = value[key] as? [String: Any] {
                let expandedNested = expanded(nested)
                for (nestedKey, nestedValue) in expandedNested where result[nestedKey] == nil {
                    result[nestedKey] = nestedValue
                }
            }
        }
        return result
    }

    private func isActive(_ info: [String: Any]) -> Bool {
        let status = (JSONValue.string(info["status"]) ?? JSONValue.string(info["instanceStatus"]) ?? "").uppercased()
        return status == "VALID" || status == "ACTIVE"
    }

    private func quotaInfo(in value: Any?) -> [String: Any]? {
        guard let value else { return nil }
        if let found = JSONValue.firstValue(for: ["codingPlanQuotaInfo", "coding_plan_quota_info"], in: value) as? [String: Any] {
            return found
        }
        return JSONValue.firstObject(
            containing: ["per5HourUsedQuota", "per5HourTotalQuota", "perWeekUsedQuota", "perWeekTotalQuota"],
            in: value
        )
    }

    private func firstInt(_ keys: [String], in object: [String: Any]) -> Int? {
        for key in keys {
            if let value = JSONValue.int(object[key]) { return value }
        }
        return nil
    }

    private func firstDate(_ keys: [String], in object: [String: Any]) -> Date? {
        for key in keys {
            if let date = DateParsing.epoch(object[key]) { return date }
        }
        return nil
    }

    private func planName(in value: Any?) -> String? {
        for key in ["planName", "plan_name", "instanceName", "packageName"] {
            if let name = JSONValue.string(JSONValue.firstValue(for: [key], in: value)) { return name }
        }
        return nil
    }
}
