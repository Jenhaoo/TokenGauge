import Foundation

/// 一条待发送的额度预警。只包含账号名、窗口名、百分比与重置时间，不含任何凭证。
struct QuotaAlert: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case threshold
        case overLimit
    }

    var accountID: UUID
    var accountName: String
    var windowTitle: String
    var usedPercent: Double
    var resetAt: Date?
    var kind: Kind
    var dedupKey: String

    var title: String {
        "\(accountName) · \(windowTitle)"
    }

    func body(now: Date) -> String {
        let countdown = Format.countdown(until: resetAt, now: now)
        switch kind {
        case .threshold:
            return String(localized: "已用 \(Format.percent(usedPercent))，\(countdown)")
        case .overLimit:
            return String(localized: "已超额，\(countdown)")
        }
    }
}

/// 根据设置与最近一次成功快照生成预警，并按 (账号, 窗口, 重置时间, 阈值) 去重。
/// 去重记录写入 UserDefaults，同一窗口周期只提醒一次；新的重置时间会重新提醒。
struct QuotaAlertEvaluator {
    static let defaultThreshold = 80
    static let allowedThresholds = [70, 80, 90, 95]

    /// 去重记录超过 60 天没有变化就清理；月度窗口也不会被误删。
    private static let retention: TimeInterval = 60 * 24 * 60 * 60
    private static let sentKey = "quotaAlert.sent.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 清除额度预警开关、阈值与去重记录，供 `--reset-state` 使用。
    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: SettingsKeys.quotaAlertsEnabled)
        defaults.removeObject(forKey: SettingsKeys.quotaAlertThreshold)
        defaults.removeObject(forKey: SettingsKeys.quotaLiveActivityEnabled)
        defaults.removeObject(forKey: sentKey)
    }

    static func threshold(in defaults: UserDefaults) -> Int {
        let stored = defaults.integer(forKey: SettingsKeys.quotaAlertThreshold)
        return allowedThresholds.contains(stored) ? stored : defaultThreshold
    }

    func pendingAlerts(
        accounts: [Account],
        snapshots: [UUID: UsageSnapshot],
        now: Date = .now
    ) -> [QuotaAlert] {
        guard defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled) else { return [] }
        let threshold = Self.threshold(in: defaults)
        var sent = Self.loadSent(defaults: defaults)
        var alerts: [QuotaAlert] = []

        for account in accounts {
            guard let snapshot = snapshots[account.id], snapshot.issue == nil else { continue }
            for window in snapshot.usage.windows {
                guard let used = window.usedPercent else { continue }
                let resetStamp = window.resetAt.map { Int($0.timeIntervalSince1970.rounded()) } ?? 0

                if used >= 100 {
                    let key = "over|\(account.id.uuidString)|\(window.title)|\(resetStamp)"
                    guard sent[key] == nil else { continue }
                    alerts.append(
                        QuotaAlert(
                            accountID: account.id,
                            accountName: account.name,
                            windowTitle: window.displayTitle,
                            usedPercent: used,
                            resetAt: window.resetAt,
                            kind: .overLimit,
                            dedupKey: key
                        )
                    )
                    sent[key] = now.timeIntervalSince1970
                } else if used >= Double(threshold) {
                    let key = "threshold|\(account.id.uuidString)|\(window.title)|\(resetStamp)|\(threshold)"
                    guard sent[key] == nil else { continue }
                    alerts.append(
                        QuotaAlert(
                            accountID: account.id,
                            accountName: account.name,
                            windowTitle: window.displayTitle,
                            usedPercent: used,
                            resetAt: window.resetAt,
                            kind: .threshold,
                            dedupKey: key
                        )
                    )
                    sent[key] = now.timeIntervalSince1970
                }
            }
        }

        if !alerts.isEmpty {
            Self.saveSent(sent, defaults: defaults, now: now)
        }
        return alerts
    }

    private static func loadSent(defaults: UserDefaults) -> [String: TimeInterval] {
        guard let data = defaults.data(forKey: sentKey),
              let decoded = try? JSONDecoder().decode([String: TimeInterval].self, from: data)
        else { return [:] }
        return decoded
    }

    private static func saveSent(_ sent: [String: TimeInterval], defaults: UserDefaults, now: Date) {
        let cutoff = now.timeIntervalSince1970 - retention
        let pruned = sent.filter { $0.value >= cutoff }
        guard let data = try? JSONEncoder().encode(pruned) else { return }
        defaults.set(data, forKey: sentKey)
    }
}
