import Foundation

/// new-api 自建网关：按用量计费，没有 5 小时 / 每周 / 每月额度窗口。
///
/// 额度来自实例的 billing 兼容接口：
/// - `GET {base}/v1/dashboard/billing/usage` 的 `total_usage` 以美元分（cents）返回；
/// - `GET {base}/v1/dashboard/billing/subscription` 的 `hard_limit_usd` 默认 1 亿表示无上限。
struct NewAPIAdapter: ProviderAdapter {
    let provider: ProviderID = .newapi

    /// new-api 用 1 亿美元表示“未设置上限”。
    static let noLimitThreshold: Decimal = 100_000_000

    func fetchUsage(account: Account, credential: CredentialRecord) async throws -> ProviderFetchResult {
        guard let key = credential.apiKey, !key.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "缺少 New API Key"))
        }
        let base = try NewAPIBaseURL.resolve(account.configuration.baseURL)
        let calendar = Self.gregorianCalendar()
        let now = Date.now
        let today = Self.dateString(now, calendar: calendar)
        let monthStart = Self.monthStartString(now, calendar: calendar)

        let monthCents = try await usageCents(base: base, key: key, start: monthStart, end: today)
        let todayCents = try await usageCents(base: base, key: key, start: today, end: today)
        let subscription = try await subscription(base: base, key: key)
        let limit = try Self.limitUSD(from: subscription)

        return ProviderFetchResult(
            usage: ProviderUsage(
                windows: [],
                balance: Self.balance(monthCents: monthCents, todayCents: todayCents, limit: limit),
                plan: nil,
                notes: []
            )
        )
    }

    /// 组合用量与上限。new-api 的部分部署会忽略 `start_date` / `end_date`，
    /// 两个区间返回同一个总数；此时把 `todayUsed` 置空，UI 只展示一个“累计已用”。
    static func balance(monthCents: Double, todayCents: Double, limit: Decimal?) -> Balance {
        let monthUsed = usd(fromCents: monthCents)
        let todayUsed = usd(fromCents: todayCents)
        let rangesIgnored = monthUsed == todayUsed
        return Balance(
            amount: limit.map { $0 - monthUsed } ?? 0,
            currency: "USD",
            paid: nil,
            granted: nil,
            used: monthUsed,
            total: limit,
            monthlyUsed: monthUsed,
            todayUsed: rangesIgnored ? nil : todayUsed
        )
    }

    // MARK: - 请求

    private func usageCents(base: URL, key: String, start: String, end: String) async throws -> Double {
        var components = URLComponents(
            url: base.appendingPathComponent("v1/dashboard/billing/usage"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "start_date", value: start),
            URLQueryItem(name: "end_date", value: end)
        ]
        guard let url = components?.url else {
            throw UsageError(.unavailable, String(localized: "无法拼接 New API 用量接口地址"))
        }
        let response = try await request(url, key: key)
        return try Self.usageCents(from: response)
    }

    private func subscription(base: URL, key: String) async throws -> HTTPResponse {
        let url = base.appendingPathComponent("v1/dashboard/billing/subscription")
        return try await request(url, key: key)
    }

    private func request(_ url: URL, key: String) async throws -> HTTPResponse {
        let response = try await HTTPClient.get(
            url,
            headers: [
                "Authorization": "Bearer \(key)",
                "Accept": "application/json"
            ],
            timeout: 20
        )
        switch response.statusCode {
        case 200..<300:
            return response
        case 401, 403:
            throw UsageError(.invalidCredential, String(localized: "API Key 无效或无权限"))
        case 404:
            throw UsageError(.unavailable, String(localized: "该实例未开放 billing 接口"))
        default:
            try HTTPClient.ensureSuccess(response, provider: .newapi)
            return response
        }
    }

    // MARK: - 解析（供单元测试直接调用）

    static func usageCents(from response: HTTPResponse) throws -> Double {
        guard let root = response.jsonObject as? [String: Any],
              let cents = JSONValue.double(root["total_usage"]),
              cents.isFinite,
              cents >= 0
        else {
            throw UsageError(.parsing, String(localized: "New API 返回了无法解析的用量数据"))
        }
        return cents
    }

    static func usd(fromCents cents: Double) -> Decimal {
        let text = String(cents)
        let value = Decimal(string: text) ?? Decimal(cents)
        return value / 100
    }

    /// 返回 `nil` 表示 new-api 的默认“无上限”。
    static func limitUSD(from response: HTTPResponse) throws -> Decimal? {
        guard let root = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "New API 返回了无法解析的额度数据"))
        }
        let hard = decimal(root["hard_limit_usd"])
        let soft = decimal(root["soft_limit_usd"])
        guard let effective = hard ?? soft else {
            throw UsageError(.parsing, String(localized: "New API 响应里没有额度上限"))
        }
        return effective >= noLimitThreshold ? nil : effective
    }

    private static func decimal(_ value: Any?) -> Decimal? {
        guard let number = JSONValue.double(value), number.isFinite else { return nil }
        return Decimal(string: String(number)) ?? Decimal(number)
    }

    // MARK: - 日期

    private static func gregorianCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static func dateString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0
        )
    }

    private static func monthStartString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        let start = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: 1)) ?? date
        return dateString(start, calendar: calendar)
    }
}
