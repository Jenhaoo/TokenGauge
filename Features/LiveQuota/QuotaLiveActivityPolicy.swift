import Foundation

/// 实时活动的启动、更新与结束策略。不依赖 ActivityKit，便于单元测试。
///
/// 规则：
/// - 「额度预警」或「实时活动」任一关闭时不启动，并结束已有活动。
/// - 成功刷新的快照中，某个窗口已用百分比达到阈值且未重置时才考虑展示。
/// - 同一账号、窗口、重置周期只开一条；已有活动时只更新内容。
/// - 不再达到阈值、窗口消失或重置时间已过时结束活动；刷新失败的账号保留旧活动。
struct QuotaLiveActivityPolicy: Sendable {
    struct Candidate: Equatable, Sendable {
        var accountID: UUID
        var accountName: String
        var provider: ProviderID
        var windowID: String
        var windowTitle: String
        var resetAt: Date?
        var usedPercent: Double
        var refreshedAt: Date
        var displayMode: QuotaDisplayMode

        var remainingPercent: Double {
            max(0, min(100, 100 - usedPercent))
        }

        var cycleKey: String {
            QuotaLiveActivityAttributes.cycleKey(
                accountID: accountID,
                windowID: windowID,
                resetAt: resetAt
            )
        }

        var contentState: QuotaLiveActivityAttributes.ContentState {
            QuotaLiveActivityAttributes.ContentState(
                usedPercent: usedPercent,
                remainingPercent: remainingPercent,
                refreshedAt: refreshedAt
            )
        }
    }

    struct Input: Sendable {
        var accounts: [Account]
        var snapshots: [UUID: UsageSnapshot]
        var displayMode: QuotaDisplayMode
        var threshold: Int
        var isEnabled: Bool
        var now: Date
    }

    /// 已存在的活动，用于判断去重与结束。
    struct ActiveActivity: Equatable, Sendable {
        var cycleKey: String
        var accountID: UUID
    }

    enum Action: Equatable, Sendable {
        case start(Candidate)
        case update(Candidate)
        case end(cycleKey: String)
    }

    func actions(for input: Input, active: [ActiveActivity]) -> [Action] {
        guard input.isEnabled else {
            return active.map(\.cycleKey).sorted().map { .end(cycleKey: $0) }
        }

        var candidates: [String: Candidate] = [:]
        var failedAccountIDs: Set<UUID> = []

        for account in input.accounts {
            guard let snapshot = input.snapshots[account.id] else { continue }
            guard snapshot.issue == nil else {
                // 刷新失败时保留上一次成功数据与正在展示的活动。
                failedAccountIDs.insert(account.id)
                continue
            }
            for window in snapshot.usage.windows {
                guard let used = window.usedPercent, used >= Double(input.threshold) else { continue }
                guard !hasReset(window.resetAt, now: input.now) else { continue }
                let candidate = Candidate(
                    accountID: account.id,
                    accountName: account.name,
                    provider: account.provider,
                    windowID: window.id,
                    windowTitle: window.title,
                    resetAt: window.resetAt,
                    usedPercent: used,
                    refreshedAt: snapshot.fetchedAt,
                    displayMode: input.displayMode
                )
                candidates[candidate.cycleKey] = candidates[candidate.cycleKey] ?? candidate
            }
        }

        let activeKeys = Set(active.map(\.cycleKey))
        var actions: [Action] = []
        for key in candidates.keys.sorted() {
            guard let candidate = candidates[key] else { continue }
            actions.append(activeKeys.contains(key) ? .update(candidate) : .start(candidate))
        }

        let keepKeys = Set(
            active
                .filter { failedAccountIDs.contains($0.accountID) }
                .map(\.cycleKey)
        )
        for key in activeKeys.subtracting(candidates.keys).subtracting(keepKeys).sorted() {
            actions.append(.end(cycleKey: key))
        }
        return actions
    }

    private func hasReset(_ resetAt: Date?, now: Date) -> Bool {
        guard let resetAt else { return false }
        return resetAt <= now
    }
}
