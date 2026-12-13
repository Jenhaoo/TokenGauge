import Foundation

/// 小组件读取的单个额度窗口。只保留展示所需字段。
struct WidgetQuotaWindow: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var usedPercent: Double?
    var resetAt: Date?

    init(id: String, title: String, usedPercent: Double?, resetAt: Date? = nil) {
        self.id = id
        self.title = title
        self.usedPercent = usedPercent
        self.resetAt = resetAt
    }

    /// 标题在写入快照时已本地化；展示时按当前语言重新解析。
    var displayTitle: String {
        LocalizedSnapshotText.resolve(title)
    }
}

/// 余额型账号的最小展示信息，不含任何凭证。
struct WidgetBalanceSnapshot: Codable, Hashable, Sendable {
    var amount: Decimal
    var currency: String
}

/// 小组件使用的账号快照。名称、供应商、窗口、余额与更新时间之外不写任何内容。
struct WidgetAccountSnapshot: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var provider: ProviderID
    var windows: [WidgetQuotaWindow]
    var balance: WidgetBalanceSnapshot?
    var updatedAt: Date

    /// 最紧迫的窗口：已用百分比最大。没有窗口时为 nil。
    var worstWindow: WidgetQuotaWindow? {
        windows.max { lhs, rhs in
            (lhs.usedPercent ?? -1) < (rhs.usedPercent ?? -1)
        }
    }

    /// 与 App 仪表盘一致：窗口取已用百分比最大值；纯余额账号为 0，排在窗口之后。
    var urgencyPercent: Double {
        windows.compactMap(\.usedPercent).max() ?? 0
    }
}

/// 写入 App Group 的非机密快照。凭证、令牌、请求头永远不会出现在这里。
struct WidgetSnapshot: Codable, Hashable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var updatedAt: Date
    var accounts: [WidgetAccountSnapshot]
    /// 额度显示口径；旧版本快照没有该字段时按已用展示。
    var displayMode: QuotaDisplayMode?

    var effectiveDisplayMode: QuotaDisplayMode { displayMode ?? .used }

    func isStale(now: Date = .now) -> Bool {
        now.timeIntervalSince(updatedAt) > WidgetShared.staleInterval
    }

    /// 按紧迫度排序；同分时较新的数据优先，再按名称。
    var rankedAccounts: [WidgetAccountSnapshot] {
        accounts.sorted { lhs, rhs in
            if lhs.urgencyPercent != rhs.urgencyPercent {
                return lhs.urgencyPercent > rhs.urgencyPercent
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    var mostUrgentAccount: WidgetAccountSnapshot? {
        rankedAccounts.first
    }

    /// 下一次时间线刷新：最近的重置时间或 30 分钟，取更早者。
    func nextRefreshDate(now: Date = .now) -> Date {
        let maximum = now.addingTimeInterval(WidgetShared.reloadInterval)
        let resets = accounts
            .flatMap(\.windows)
            .compactMap(\.resetAt)
            .filter { $0 > now }
        guard let nextReset = resets.min() else { return maximum }
        return min(nextReset, maximum)
    }

    /// 供小组件画廊预览使用的示例数据。
    static var placeholder: WidgetSnapshot {
        let now = Date.now
        return WidgetSnapshot(
            schemaVersion: currentSchemaVersion,
            updatedAt: now,
            accounts: [
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: String(localized: "工作"),
                    provider: .claude,
                    windows: [
                        WidgetQuotaWindow(
                            id: "session",
                            title: String(localized: "5 小时窗口"),
                            usedPercent: 82,
                            resetAt: now.addingTimeInterval(2 * 3600 + 14 * 60)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                ),
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "Gemini",
                    provider: .gemini,
                    windows: [
                        WidgetQuotaWindow(
                            id: "pro",
                            title: "Pro",
                            usedPercent: 92,
                            resetAt: now.addingTimeInterval(5 * 3600)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                )
            ],
            displayMode: .used
        )
    }
}

/// 快照的编解码与 App Group 存取。UserDefaults 只保存这段 JSON，不保存凭证。
enum WidgetSnapshotStore {
    static func encode(_ snapshot: WidgetSnapshot) throws -> Data {
        try JSONEncoder().encode(snapshot)
    }

    static func decode(_ data: Data) throws -> WidgetSnapshot {
        try JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: WidgetSnapshot, to defaults: UserDefaults?) {
        guard let defaults, let data = try? encode(snapshot) else { return }
        defaults.set(data, forKey: WidgetShared.snapshotKey)
    }

    static func load(from defaults: UserDefaults?) -> WidgetSnapshot? {
        guard let defaults, let data = defaults.data(forKey: WidgetShared.snapshotKey) else { return nil }
        return try? decode(data)
    }

    static func loadDefault() -> WidgetSnapshot? {
        load(from: UserDefaults(suiteName: WidgetShared.appGroupIdentifier))
    }
}
