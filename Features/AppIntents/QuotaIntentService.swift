import AppIntents
import Foundation

/// App Intents 的无 UI 数据入口：读取本地持久化，刷新时复用 `QuotaRefreshEngine`。
/// 不依赖 UsageStore，因此冷启动、锁屏或 App 未打开时也能执行。
struct QuotaIntentService: Sendable {
    typealias Fetcher = @Sendable (Account) async -> QuotaRefreshEngine.Outcome
    typealias HistoryStoreProvider = @MainActor @Sendable () -> HistoryStore

    private let persistence: Persistence
    private let fetch: Fetcher
    private let makeHistoryStore: HistoryStoreProvider

    init(
        persistence: Persistence = Persistence(),
        fetch: @escaping Fetcher = { await QuotaRefreshEngine.fetch(account: $0) },
        historyStore: @escaping HistoryStoreProvider = { HistoryStore() }
    ) {
        self.persistence = persistence
        self.fetch = fetch
        self.makeHistoryStore = historyStore
    }

    // MARK: - 账号

    func accounts() -> [Account] {
        persistence.load().accounts.sorted { lhs, rhs in
            if lhs.provider != rhs.provider {
                return lhs.provider.rawValue < rhs.provider.rawValue
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: - 查询

    /// 不传账号时汇总最需要关注的账号；传账号时返回该账号各窗口与余额。
    func summary(accountID: UUID?, displayMode: QuotaDisplayMode) throws -> QuotaSummary {
        let state = persistence.load()
        guard !state.accounts.isEmpty else { throw QuotaIntentError.noAccounts }
        let snapshots = Dictionary(uniqueKeysWithValues: state.snapshots.map { ($0.accountID, $0) })

        if let accountID {
            guard let account = state.accounts.first(where: { $0.id == accountID }) else {
                throw QuotaIntentError.accountNotFound
            }
            guard let snapshot = snapshots[accountID] else {
                throw QuotaIntentError.noData(account.name)
            }
            return try makeSummary(account: account, snapshot: snapshot, displayMode: displayMode)
        }

        let candidates = state.accounts.compactMap { account -> (Account, UsageSnapshot)? in
            guard let snapshot = snapshots[account.id], !isEmpty(snapshot.usage) else { return nil }
            return (account, snapshot)
        }
        guard !candidates.isEmpty else { throw QuotaIntentError.noQuotaData }

        let top = candidates.sorted { lhs, rhs in
            let left = urgency(lhs.1)
            let right = urgency(rhs.1)
            if left != right { return left > right }
            return lhs.0.name.localizedStandardCompare(rhs.0.name) == .orderedAscending
        }[0]

        var summary = try makeSummary(account: top.0, snapshot: top.1, displayMode: displayMode)
        summary.isAggregate = true
        summary.accountCount = state.accounts.count
        return summary
    }

    // MARK: - 刷新

    /// 刷新全部或指定账号，写回本地快照与小组件数据。
    func refresh(
        accountID: UUID?,
        displayMode: QuotaDisplayMode,
        writeWidget: Bool = true
    ) async throws -> QuotaRefreshSummary {
        let state = persistence.load()
        let targets: [Account]
        if let accountID {
            guard let account = state.accounts.first(where: { $0.id == accountID }) else {
                throw QuotaIntentError.accountNotFound
            }
            targets = [account]
        } else {
            guard !state.accounts.isEmpty else { throw QuotaIntentError.noAccounts }
            targets = state.accounts
        }

        var outcomes: [QuotaRefreshEngine.Outcome] = []
        await withTaskGroup(of: QuotaRefreshEngine.Outcome.self) { group in
            for account in targets {
                group.addTask { await self.fetch(account) }
            }
            for await outcome in group {
                outcomes.append(outcome)
            }
        }

        var current = persistence.load()
        var snapshots = Dictionary(uniqueKeysWithValues: current.snapshots.map { ($0.accountID, $0) })
        for outcome in outcomes {
            snapshots[outcome.accountID] = QuotaRefreshEngine.snapshot(
                for: outcome,
                existing: snapshots[outcome.accountID]
            )
            if case .success(let result) = outcome.result, let refreshed = result.refreshedCredential {
                try? KeychainStore.save(
                    refreshed,
                    for: outcome.accountID,
                    profile: QuotaRefreshEngine.credentialProfile
                )
            }
        }
        current.snapshots = Array(snapshots.values)
        persistence.save(current)
        await recordHistory(outcomes: outcomes, accounts: current.accounts)
        NotificationCenter.default.post(name: .quotaIntentDidRefresh, object: nil)

        if writeWidget {
            let accounts = current.accounts
            await MainActor.run {
                _ = WidgetSnapshotWriter().write(accounts: accounts, snapshots: snapshots, displayMode: displayMode)
            }
        }

        var succeeded = 0
        var failures: [String] = []
        let names = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.name) })
        for outcome in outcomes {
            switch outcome.result {
            case .success:
                succeeded += 1
            case .failure(let error):
                let name = names[outcome.accountID] ?? String(localized: "账号")
                failures.append(String(localized: "\(name)：\(error.message)"))
            }
        }
        return QuotaRefreshSummary(
            total: outcomes.count,
            succeeded: succeeded,
            failed: failures.count,
            failureMessages: failures
        )
    }

    // MARK: - 私有

    /// App Intents 与 App 内刷新共用同一份历史写入规则；失败结果不写。
    @MainActor
    private func recordHistory(outcomes: [QuotaRefreshEngine.Outcome], accounts: [Account]) {
        makeHistoryStore().record(outcomes: outcomes, accounts: accounts)
    }

    private func isEmpty(_ usage: ProviderUsage) -> Bool {
        usage.windows.isEmpty && usage.balance == nil
    }

    private func urgency(_ snapshot: UsageSnapshot) -> Double {
        if let maxUsed = snapshot.usage.windows.compactMap(\.usedPercent).max() {
            return maxUsed
        }
        if let balance = snapshot.usage.balance, let total = balance.total, total > 0,
           let used = balance.used {
            return min(100, max(0, NSDecimalNumber(decimal: used / total * 100).doubleValue))
        }
        return 0
    }

    private func makeSummary(
        account: Account,
        snapshot: UsageSnapshot,
        displayMode: QuotaDisplayMode
    ) throws -> QuotaSummary {
        guard !isEmpty(snapshot.usage) else {
            if let issue = snapshot.issue {
                throw QuotaIntentError.refreshFailed(account.name, issue.displayMessage)
            }
            throw QuotaIntentError.noData(account.name)
        }

        let formatter = QuotaDisplayFormatter(mode: displayMode)
        var lines: [QuotaSummaryLine] = []

        for window in snapshot.usage.sortedWindows {
            let value: String
            if let display = formatter.displayPercent(forUsed: window.usedPercent) {
                value = "\(displayMode.title) \(Int(display.rounded()))%"
            } else {
                value = window.displayDetail ?? "—"
            }
            lines.append(QuotaSummaryLine(id: window.id, title: window.displayTitle, value: value))
        }

        if let balance = snapshot.usage.balance {
            lines.append(
                QuotaSummaryLine(
                    id: "balance",
                    title: String(localized: "余额"),
                    value: Format.money(balance.amount, currency: balance.currency)
                )
            )
            if let used = balance.used, let total = balance.total {
                lines.append(
                    QuotaSummaryLine(
                        id: "used",
                        title: String(localized: "已用"),
                        value: "\(Format.money(used, currency: balance.currency)) / \(Format.money(total, currency: balance.currency))"
                    )
                )
            }
            if let today = balance.todayUsed {
                lines.append(
                    QuotaSummaryLine(
                        id: "today-used",
                        title: String(localized: "今日已用"),
                        value: Format.money(today, currency: balance.currency)
                    )
                )
            }
        }

        let footnote = snapshot.issue.map { String(localized: "上次刷新失败：\($0.displayMessage)") }
        let subtitle = snapshot.usage.plan ?? ""

        return QuotaSummary(
            accountName: account.name,
            provider: account.provider,
            subtitle: subtitle,
            lines: lines,
            footnote: footnote,
            isAggregate: false,
            accountCount: nil
        )
    }
}

// MARK: - 结果模型

struct QuotaSummaryLine: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var value: String
}

struct QuotaSummary: Sendable {
    var accountName: String
    var provider: ProviderID
    var subtitle: String
    var lines: [QuotaSummaryLine]
    var footnote: String?
    var isAggregate: Bool
    var accountCount: Int?

    var systemImageName: String { provider.symbolName }

    /// Siri / 快捷指令朗读与展示的纯文本。
    var dialog: String {
        var parts: [String] = []
        if isAggregate {
            let prefix = accountCount.map { String(localized: "共 \($0) 个账号，") } ?? ""
            parts.append(String(localized: "\(prefix)最需要关注：\(accountName)（\(provider.displayName)）"))
        } else {
            let suffix = subtitle.isEmpty ? "" : " · \(subtitle)"
            parts.append(String(localized: "\(accountName)（\(provider.displayName)）\(suffix)"))
        }
        parts.append(contentsOf: lines.map { String(localized: "\($0.title)：\($0.value)") })
        if let footnote { parts.append(footnote) }
        return parts.joined(separator: "\n")
    }
}

struct QuotaRefreshSummary: Sendable {
    var total: Int
    var succeeded: Int
    var failed: Int
    var failureMessages: [String]

    var dialog: String {
        guard failed > 0 else {
            return String(localized: "已刷新 \(succeeded) 个账号，全部成功。")
        }
        let reasons = failureMessages.prefix(2).joined(separator: String(localized: "；"))
        return String(localized: "已刷新 \(succeeded) 个账号，\(failed) 个失败：\(reasons)")
    }
}

// MARK: - 错误

enum QuotaIntentError: LocalizedError, CustomLocalizedStringResourceConvertible, Sendable {
    case noAccounts
    case accountNotFound
    case noData(String)
    case noQuotaData
    case refreshFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .noAccounts:
            String(localized: "还没有账号，请先打开 TokenGauge 添加账号。")
        case .accountNotFound:
            String(localized: "找不到这个账号，可能已被删除。")
        case .noData(let name):
            String(localized: "「\(name)」还没有额度数据，请先刷新。")
        case .noQuotaData:
            String(localized: "还没有可用的额度数据，请先打开 TokenGauge 刷新。")
        case .refreshFailed(let name, let message):
            String(localized: "「\(name)」刷新失败：\(message)")
        }
    }

    var localizedStringResource: LocalizedStringResource {
        LocalizedStringResource(stringLiteral: errorDescription ?? String(localized: "操作失败"))
    }
}
