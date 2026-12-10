import BackgroundTasks
import Foundation

/// 注册并调度后台额度刷新。系统决定何时运行，App 只提交最早开始时间。
@MainActor
final class BackgroundRefreshController {
    static let shared = BackgroundRefreshController()
    static let taskIdentifier = "com.aiciz.tokengauge.refresh"
    static let allowedIntervals = [30, 60, 120, 240]
    static let defaultInterval = 60

    private var store: UsageStore?
    private var didRegister = false

    private init() {}

    func start(store: UsageStore) {
        self.store = store
        guard !didRegister else {
            scheduleIfEnabled()
            return
        }
        didRegister = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                await BackgroundRefreshController.shared.run(refreshTask)
            }
        }
        scheduleIfEnabled()
    }

    /// 按设置重新提交后台任务；关闭时只撤销尚未执行的请求。
    func scheduleIfEnabled() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
        guard Self.isEnabled() else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(
            timeIntervalSinceNow: Self.earliestInterval(forMinutes: Self.intervalMinutes())
        )
        BGTaskScheduler.shared.submitTaskRequest(request) { _ in }
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        (defaults.object(forKey: SettingsKeys.backgroundRefreshEnabled) as? Bool) ?? true
    }

    /// 读取已保存的间隔；未设置或不在允许值时回退到默认 60 分钟。
    static func intervalMinutes(in defaults: UserDefaults = .standard) -> Int {
        let stored = defaults.integer(forKey: SettingsKeys.backgroundRefreshInterval)
        return allowedIntervals.contains(stored) ? stored : defaultInterval
    }

    static func earliestInterval(forMinutes minutes: Int) -> TimeInterval {
        TimeInterval(minutes) * 60
    }

    private func run(_ task: BGAppRefreshTask) async {
        // 先重新排下一次，避免本次运行失败后不再有后台机会。
        scheduleIfEnabled()

        guard let store else {
            task.setTaskCompleted(success: false)
            return
        }

        let work = Task { @MainActor in
            await store.refreshAll()
            return true
        }
        task.expirationHandler = {
            work.cancel()
        }
        let success = await work.value
        task.setTaskCompleted(success: success)
    }
}
