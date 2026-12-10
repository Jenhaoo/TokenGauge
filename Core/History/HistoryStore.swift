import Foundation
import Observation
import SwiftData

/// 额度历史的本地存储。每次成功刷新后由 App 内与 App Intents 两条路径追加采样。
/// 同一账号 + 窗口在同一分钟内只保留一条；数据保留 30 天，超期自动裁剪。
@MainActor
@Observable
final class HistoryStore {
    /// 采样保留天数。
    static let retentionDays = 30

    private let container: ModelContainer
    private let context: ModelContext
    private let calendar = Calendar.current

    /// 每次写入后递增，供界面感知数据变化。
    private(set) var revision = 0

    init(container: ModelContainer? = nil) {
        let resolved = container ?? Self.makeContainer()
        self.container = resolved
        let context = ModelContext(resolved)
        context.autosaveEnabled = false
        self.context = context
    }

    /// App 使用磁盘容器；创建失败时退回内存容器，保证界面仍可使用。
    private static func makeContainer() -> ModelContainer {
        if let container = try? ModelContainer(for: QuotaSample.self) {
            return container
        }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        guard let fallback = try? ModelContainer(for: QuotaSample.self, configurations: configuration) else {
            preconditionFailure("无法创建额度历史存储")
        }
        return fallback
    }

    // MARK: - 写入

    /// 记录一次刷新中成功的结果。App 内刷新与 App Intents 刷新共用，
    /// 失败结果不写入；分钟级去重与 30 天裁剪由 `append` 统一处理。
    func record(outcomes: [QuotaRefreshEngine.Outcome], accounts: [Account], now: Date = .now) {
        let accountsByID = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        for outcome in outcomes {
            guard case .success = outcome.result,
                  let account = accountsByID[outcome.accountID] else { continue }
            append(
                account: account,
                snapshot: QuotaRefreshEngine.snapshot(for: outcome, existing: nil),
                now: now
            )
        }
    }

    /// 记录一次成功刷新中的全部额度窗口。
    func append(account: Account, snapshot: UsageSnapshot, now: Date = .now) {
        for window in snapshot.usage.windows {
            guard let usedPercent = window.usedPercent else { continue }
            guard !hasSample(
                accountID: account.id,
                windowTitle: window.title,
                capturedAt: snapshot.fetchedAt
            ) else { continue }
            context.insert(
                QuotaSample(
                    accountID: account.id,
                    provider: account.provider.rawValue,
                    windowTitle: window.title,
                    resetAt: window.resetAt,
                    usedPercent: usedPercent,
                    capturedAt: snapshot.fetchedAt
                )
            )
        }
        prune(now: now)
        save()
        revision += 1
    }

    /// 删除超过保留期的采样。
    func prune(now: Date = .now) {
        let cutoff = now.addingTimeInterval(-Double(Self.retentionDays) * 86_400)
        let descriptor = FetchDescriptor<QuotaSample>(
            predicate: #Predicate { $0.capturedAt < cutoff }
        )
        guard let expired = try? context.fetch(descriptor), !expired.isEmpty else { return }
        for sample in expired { context.delete(sample) }
        save()
        revision += 1
    }

    /// 删除账号时一并清理其历史，避免留下无主数据。
    func deleteSamples(accountID: UUID) {
        let descriptor = FetchDescriptor<QuotaSample>(
            predicate: #Predicate { $0.accountID == accountID }
        )
        guard let samples = try? context.fetch(descriptor), !samples.isEmpty else { return }
        for sample in samples { context.delete(sample) }
        save()
        revision += 1
    }

    /// 清空全部历史，供 `--reset-state` 使用。
    func reset() {
        if let samples = try? context.fetch(FetchDescriptor<QuotaSample>()) {
            for sample in samples { context.delete(sample) }
        }
        save()
        revision += 1
    }

    // MARK: - 读取

    /// 指定账号与窗口在时间范围内的采样，按时间升序。
    func samples(accountID: UUID, windowTitle: String, since: Date) -> [QuotaSample] {
        let descriptor = FetchDescriptor<QuotaSample>(
            predicate: #Predicate {
                $0.accountID == accountID
                    && $0.windowTitle == windowTitle
                    && $0.capturedAt >= since
            },
            sortBy: [SortDescriptor(\.capturedAt, order: .forward)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// 该账号历史上出现过的窗口标题，按首次采样时间排序。
    func windowTitles(accountID: UUID) -> [String] {
        let descriptor = FetchDescriptor<QuotaSample>(
            predicate: #Predicate { $0.accountID == accountID },
            sortBy: [SortDescriptor(\.capturedAt, order: .forward)]
        )
        let samples = (try? context.fetch(descriptor)) ?? []
        var seen = Set<String>()
        var titles: [String] = []
        for sample in samples where seen.insert(sample.windowTitle).inserted {
            titles.append(sample.windowTitle)
        }
        return titles
    }

    // MARK: - 私有

    /// 同一账号与窗口最近一条采样是否落在同一分钟。
    private func hasSample(accountID: UUID, windowTitle: String, capturedAt: Date) -> Bool {
        var descriptor = FetchDescriptor<QuotaSample>(
            predicate: #Predicate {
                $0.accountID == accountID && $0.windowTitle == windowTitle
            }
        )
        descriptor.sortBy = [SortDescriptor(\.capturedAt, order: .reverse)]
        descriptor.fetchLimit = 1
        guard let latest = try? context.fetch(descriptor).first else { return false }
        return calendar.isDate(latest.capturedAt, equalTo: capturedAt, toGranularity: .minute)
    }

    private func save() {
        try? context.save()
    }
}
