import Foundation
import WidgetKit

/// 把最新额度快照写入 App Group，供小组件读取。只写展示字段，凭证永远不会进入共享容器。
struct WidgetSnapshotWriter {
    private let defaults: UserDefaults?

    init(suiteName: String = WidgetShared.appGroupIdentifier) {
        defaults = UserDefaults(suiteName: suiteName)
    }

    @MainActor
    @discardableResult
    func write(
        accounts: [Account],
        snapshots: [UUID: UsageSnapshot],
        displayMode: QuotaDisplayMode,
        now: Date = .now
    ) -> WidgetSnapshot {
        let snapshot = WidgetSnapshot.make(
            accounts: accounts,
            snapshots: snapshots,
            displayMode: displayMode,
            now: now
        )
        WidgetSnapshotStore.save(snapshot, to: defaults)
        WidgetCenter.shared.reloadAllTimelines()
        return snapshot
    }
}

extension WidgetSnapshot {
    /// 由账号与最近一次快照生成小组件快照；没有可展示数据的账号会被跳过。
    static func make(
        accounts: [Account],
        snapshots: [UUID: UsageSnapshot],
        displayMode: QuotaDisplayMode = .used,
        now: Date = .now
    ) -> WidgetSnapshot {
        let items = accounts.compactMap { account -> WidgetAccountSnapshot? in
            guard let snapshot = snapshots[account.id] else { return nil }
            let usage = snapshot.usage
            guard !usage.windows.isEmpty || usage.balance != nil else { return nil }
            return WidgetAccountSnapshot(
                id: account.id,
                name: account.name,
                provider: account.provider,
                windows: usage.sortedWindows.map { window in
                    WidgetQuotaWindow(
                        id: window.id,
                        title: window.title,
                        usedPercent: window.usedPercent,
                        resetAt: window.resetAt
                    )
                },
                balance: usage.balance.map {
                    WidgetBalanceSnapshot(amount: $0.amount, currency: $0.currency)
                },
                updatedAt: snapshot.fetchedAt
            )
        }
        return WidgetSnapshot(
            schemaVersion: WidgetSnapshot.currentSchemaVersion,
            updatedAt: now,
            accounts: items,
            displayMode: displayMode
        )
    }
}
