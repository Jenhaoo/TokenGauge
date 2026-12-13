import ActivityKit
import Foundation

/// 额度实时活动的固定属性。创建后不可变更；窗口或重置周期变化会开一条新活动。
struct QuotaLiveActivityAttributes: ActivityAttributes {
    /// 随每次刷新更新的动态内容。
    struct ContentState: Codable, Hashable, Sendable {
        /// 已用百分比，0...100。
        var usedPercent: Double
        /// 剩余百分比，0...100。
        var remainingPercent: Double
        /// 最近一次成功刷新的时间。
        var refreshedAt: Date
    }

    var accountID: UUID
    var accountName: String
    var provider: ProviderID
    var windowID: String
    var windowTitle: String
    var resetAt: Date?
    /// 创建活动时的额度显示口径；切换口径会结束旧活动并按新口径重开。
    var displayMode: QuotaDisplayMode

    /// 同一账号、同一窗口、同一重置周期只保留一条活动。
    var cycleKey: String {
        Self.cycleKey(accountID: accountID, windowID: windowID, resetAt: resetAt)
    }

    /// 窗口标题在创建活动时已本地化；展示时按当前语言重新解析。
    var displayWindowTitle: String {
        LocalizedSnapshotText.resolve(windowTitle)
    }

    static func cycleKey(accountID: UUID, windowID: String, resetAt: Date?) -> String {
        let resetStamp = resetAt.map { Int($0.timeIntervalSince1970.rounded()) } ?? 0
        return "\(accountID.uuidString)|\(windowID)|\(resetStamp)"
    }
}
