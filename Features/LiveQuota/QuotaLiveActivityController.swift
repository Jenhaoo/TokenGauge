@preconcurrency import ActivityKit
import Foundation

/// 把 `QuotaLiveActivityPolicy` 的决策落到 ActivityKit。
/// 只在 App 进程内创建、更新、结束活动；小组件扩展只负责渲染。
@MainActor
final class QuotaLiveActivityController {
    static let shared = QuotaLiveActivityController()

    /// 系统对单条实时活动的展示有上限；只在这个范围内预约重置时自动结束。
    private static let maximumScheduledLifetime: TimeInterval = 12 * 60 * 60

    private let defaults: UserDefaults
    private let policy = QuotaLiveActivityPolicy()
    private var activities: [String: Activity<QuotaLiveActivityAttributes>] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 刷新成功后调用：开启时按阈值启动/更新，关闭或不再满足条件时结束。
    func sync(
        accounts: [Account],
        snapshots: [UUID: UsageSnapshot],
        displayMode: QuotaDisplayMode,
        now: Date = .now
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        rebuildRegistry()

        let input = QuotaLiveActivityPolicy.Input(
            accounts: accounts,
            snapshots: snapshots,
            displayMode: displayMode,
            threshold: QuotaAlertEvaluator.threshold(in: defaults),
            isEnabled: Self.isEnabled(in: defaults),
            now: now
        )
        let active = activities.map { key, activity in
            QuotaLiveActivityPolicy.ActiveActivity(
                cycleKey: key,
                accountID: activity.attributes.accountID
            )
        }
        let actions = policy.actions(for: input, active: active)

        // 先结束再启动，确保重置周期切换时系统名额已释放。
        for case .end(let key) in actions {
            await end(key)
        }
        for action in actions {
            switch action {
            case .start(let candidate):
                start(candidate, displayMode: displayMode)
            case .update(let candidate):
                await update(candidate, displayMode: displayMode)
            case .end:
                break
            }
        }
    }

    /// 关闭「实时活动」或「额度预警」时立即结束全部活动。
    func endAll() async {
        rebuildRegistry()
        let current = activities.values
        activities.removeAll()
        for activity in current {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        let liveActivities = defaults.object(forKey: SettingsKeys.quotaLiveActivityEnabled) as? Bool ?? true
        return liveActivities && defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled)
    }

    // MARK: - ActivityKit

    private func rebuildRegistry() {
        var current: [String: Activity<QuotaLiveActivityAttributes>] = [:]
        for activity in Activity<QuotaLiveActivityAttributes>.activities
        where activity.activityState == .active || activity.activityState == .stale {
            current[activity.attributes.cycleKey] = activity
        }
        activities = current
    }

    private func start(_ candidate: QuotaLiveActivityPolicy.Candidate, displayMode: QuotaDisplayMode) {
        let attributes = QuotaLiveActivityAttributes(
            accountID: candidate.accountID,
            accountName: candidate.accountName,
            provider: candidate.provider,
            windowID: candidate.windowID,
            windowTitle: candidate.windowTitle,
            resetAt: candidate.resetAt,
            displayMode: displayMode
        )
        let content = ActivityContent(
            state: candidate.contentState,
            staleDate: candidate.resetAt,
            relevanceScore: candidate.usedPercent
        )
        do {
            let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activities[attributes.cycleKey] = activity
            scheduleEnd(for: activity, at: candidate.resetAt)
        } catch {
            // 系统限制、活动数量上限或后台启动失败：不影响额度刷新本身。
        }
    }

    private func update(
        _ candidate: QuotaLiveActivityPolicy.Candidate,
        displayMode: QuotaDisplayMode
    ) async {
        guard let activity = activities[candidate.cycleKey] else {
            start(candidate, displayMode: displayMode)
            return
        }
        if activity.attributes.displayMode != displayMode {
            // 显示口径存在固定属性里，切换后只能结束旧活动再按新口径重开。
            activities[candidate.cycleKey] = nil
            await activity.end(nil, dismissalPolicy: .immediate)
            start(candidate, displayMode: displayMode)
            return
        }
        let content = ActivityContent(
            state: candidate.contentState,
            staleDate: candidate.resetAt,
            relevanceScore: candidate.usedPercent
        )
        await activity.update(content)
    }

    private func end(_ key: String) async {
        guard let activity = activities.removeValue(forKey: key) else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }

    /// 重置时自动结束；超过系统展示上限的窗口交给系统自动结束。
    private func scheduleEnd(for activity: Activity<QuotaLiveActivityAttributes>, at resetAt: Date?) {
        guard let resetAt else { return }
        let interval = resetAt.timeIntervalSinceNow
        guard interval > 0, interval <= Self.maximumScheduledLifetime else { return }
        Task {
            try? await Task.sleep(for: .seconds(interval))
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
