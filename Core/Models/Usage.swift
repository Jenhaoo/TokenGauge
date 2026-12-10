import Foundation

/// 一个额度窗口：5 小时 / 每周 / 每月 / 单模型 / 余额。
struct QuotaWindow: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case session
        case weekly
        case monthly
        case model
        case time

        var defaultTitle: String {
            switch self {
            case .session: String(localized: "5 小时")
            case .weekly: String(localized: "每周")
            case .monthly: String(localized: "每月")
            case .model: String(localized: "额度")
            case .time: String(localized: "周期")
            }
        }

        /// 越靠前越优先展示。
        var sortRank: Int {
            switch self {
            case .session: 0
            case .weekly: 1
            case .monthly: 2
            case .model: 3
            case .time: 4
            }
        }
    }

    var id: String
    var kind: Kind
    var title: String
    /// 已用百分比，0...100。
    var usedPercent: Double?
    var resetAt: Date?
    var windowSeconds: TimeInterval?
    var detail: String?
    var isOverLimit: Bool

    init(
        id: String,
        kind: Kind,
        title: String? = nil,
        usedPercent: Double?,
        resetAt: Date? = nil,
        windowSeconds: TimeInterval? = nil,
        detail: String? = nil,
        isOverLimit: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title ?? kind.defaultTitle
        self.usedPercent = usedPercent
        self.resetAt = resetAt
        self.windowSeconds = windowSeconds
        self.detail = detail
        self.isOverLimit = isOverLimit
    }

    var remainingPercent: Double? {
        guard let usedPercent else { return nil }
        return max(0, min(100, 100 - usedPercent))
    }

    var clampedUsed: Double {
        max(0, min(100, usedPercent ?? 0))
    }
}

struct Balance: Codable, Hashable, Sendable {
    var amount: Decimal
    var currency: String
    var paid: Decimal?
    var granted: Decimal?
    var used: Decimal?
    var total: Decimal?
    /// New API 等按周期统计的供应商：本月已用金额；区间被实例忽略时为累计已用。
    var monthlyUsed: Decimal?
    /// New API 等按周期统计的供应商：今日已用金额；为 nil 表示实例忽略日期区间，只展示累计值。
    var todayUsed: Decimal?

    var currencySymbol: String {
        switch currency.uppercased() {
        case "CNY": "¥"
        case "USD": "$"
        case "EUR": "€"
        case "GBP": "£"
        default: currency + " "
        }
    }
}

struct UsageNote: Codable, Hashable, Identifiable, Sendable {
    var id: String { label }
    var label: String
    var value: String
}

/// 供应商适配器的统一输出。
struct ProviderUsage: Codable, Hashable, Sendable {
    var windows: [QuotaWindow]
    var balance: Balance?
    var plan: String?
    var notes: [UsageNote]

    init(
        windows: [QuotaWindow] = [],
        balance: Balance? = nil,
        plan: String? = nil,
        notes: [UsageNote] = []
    ) {
        self.windows = windows
        self.balance = balance
        self.plan = plan
        self.notes = notes
    }

    var sortedWindows: [QuotaWindow] {
        windows.sorted { lhs, rhs in
            if lhs.kind.sortRank != rhs.kind.sortRank {
                return lhs.kind.sortRank < rhs.kind.sortRank
            }
            return lhs.title < rhs.title
        }
    }

    /// 用于“按紧迫度排序”：最接近上限的那个窗口。
    var urgencyPercent: Double {
        windows.compactMap(\.usedPercent).max() ?? 0
    }

    /// 是否至少有一个可展示的额度来源（窗口或余额）。
    /// 自定义站点等不提供额度接口的账号为空，界面应显示中性状态而不是 0%。
    var hasQuotaData: Bool {
        !windows.isEmpty || balance != nil
    }
}

enum UsageIssueKind: String, Codable, Sendable {
    case invalidCredential
    case rateLimited
    case network
    case parsing
    case unavailable

    var title: String {
        switch self {
        case .invalidCredential: String(localized: "凭证失效")
        case .rateLimited: String(localized: "请求受限")
        case .network: String(localized: "网络错误")
        case .parsing: String(localized: "数据异常")
        case .unavailable: String(localized: "暂不可用")
        }
    }
}

struct UsageIssue: Codable, Hashable, Sendable {
    var kind: UsageIssueKind
    var message: String
    var occurredAt: Date
}

struct UsageSnapshot: Codable, Hashable, Identifiable, Sendable {
    var accountID: UUID
    var fetchedAt: Date
    var usage: ProviderUsage
    var issue: UsageIssue?

    var id: UUID { accountID }
}

struct UsageError: LocalizedError, Sendable {
    var kind: UsageIssueKind
    var message: String

    init(_ kind: UsageIssueKind, _ message: String) {
        self.kind = kind
        self.message = message
    }

    var errorDescription: String? { message }
}
