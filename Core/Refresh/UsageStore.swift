import Foundation
import Observation

@MainActor
@Observable
final class UsageStore {
    private(set) var accounts: [Account] = []
    private(set) var snapshots: [UUID: UsageSnapshot] = [:]
    var selectedAccountID: UUID?
    private(set) var isRefreshing = false
    private(set) var refreshingAccountIDs: Set<UUID> = []
    /// 同步开启后，索引已到但凭证尚未通过 iCloud 钥匙串送达的账号。
    private(set) var pendingSyncAccountIDs: Set<UUID> = []
    /// 同步开关或索引写入的最近一次错误。
    private(set) var syncErrorMessage: String?
    /// 额度显示口径：已用（默认）或剩余。变更后立即写入小组件快照。
    private(set) var displayMode: QuotaDisplayMode = .used

    let iCloud: ICloudSyncController
    let history: HistoryStore

    private let persistence = Persistence()
    private let widgetWriter = WidgetSnapshotWriter()

    init() {
        iCloud = ICloudSyncController()
        history = HistoryStore()

        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--reset-state") {
            persistence.reset()
            try? KeychainStore.deleteAll()
            UserDefaults.standard.removeObject(forKey: SettingsKeys.lockOnLaunch)
            QuotaDisplayMode.reset(in: .standard)
            iCloud.resetLocalPreference()
            CollapseStateStore.reset()
            OrderStore.reset()
            QuotaAlertEvaluator.reset()
            history.reset()
        }

        displayMode = QuotaDisplayMode.stored(in: .standard)

        let state = persistence.load()
        accounts = state.accounts
        snapshots = Dictionary(uniqueKeysWithValues: state.snapshots.map { ($0.accountID, $0) })
        selectedAccountID = state.selectedAccountID

        if iCloud.isEnabled {
            applySyncedIndexIfAvailable()
        }
        refreshPendingSyncState()
    }

    // MARK: - 读取

    var selectedAccount: Account? {
        accounts.first { $0.id == selectedAccountID }
    }

    var lastRefreshed: Date? {
        snapshots.values.filter { $0.issue == nil }.map(\.fetchedAt).max()
    }

    var sections: [ProviderSection] {
        Dictionary(grouping: accounts, by: \.provider)
            .map { provider, accounts in
                let sorted = ProviderSection.rankedAccounts(
                    accounts,
                    urgency: { urgency(for: $0) },
                    hasQuotaData: { hasQuotaData($0) }
                )
                let topUrgency = sorted.map { urgency(for: $0) }.max() ?? 0
                return ProviderSection(provider: provider, accounts: sorted, urgency: topUrgency)
            }
            .sorted { lhs, rhs in
                if lhs.urgency != rhs.urgency { return lhs.urgency > rhs.urgency }
                return lhs.provider.displayName < rhs.provider.displayName
            }
    }

    func account(withID id: UUID) -> Account? {
        accounts.first { $0.id == id }
    }

    func snapshot(for account: Account) -> UsageSnapshot? {
        snapshots[account.id]
    }

    func urgency(for account: Account) -> Double {
        guard let snapshot = snapshots[account.id] else { return 0 }
        if let maxUsed = snapshot.usage.windows.compactMap(\.usedPercent).max() {
            return maxUsed
        }
        if let balance = snapshot.usage.balance, let total = balance.total, total > 0,
           let used = balance.used {
            return min(100, max(0, NSDecimalNumber(decimal: used / total * 100).doubleValue))
        }
        return 0
    }

    /// 是否已有可展示的额度数据（窗口或余额）；自定义站点通常为 false。
    func hasQuotaData(_ account: Account) -> Bool {
        snapshots[account.id]?.usage.hasQuotaData ?? false
    }

    // MARK: - 额度显示口径

    /// 切换口径并立即刷新小组件快照；通知与排序仍按已用计算，不受影响。
    func setDisplayMode(_ mode: QuotaDisplayMode) {
        guard mode != displayMode else { return }
        displayMode = mode
        mode.store(in: .standard)
        writeWidgetSnapshot()
        Task {
            await QuotaLiveActivityController.shared.sync(
                accounts: accounts,
                snapshots: snapshots,
                displayMode: mode
            )
        }
    }

    // MARK: - 刷新

    func refreshAll() async {
        guard !isRefreshing else { return }
        refreshPendingSyncState()
        let targets = accounts.filter { !pendingSyncAccountIDs.contains($0.id) }
        guard !targets.isEmpty else { return }
        isRefreshing = true
        refreshingAccountIDs = Set(targets.map(\.id))

        var outcomes: [QuotaRefreshEngine.Outcome] = []
        await withTaskGroup(of: QuotaRefreshEngine.Outcome.self) { group in
            for account in targets {
                group.addTask {
                    await QuotaRefreshEngine.fetch(account: account)
                }
            }
            for await outcome in group {
                outcomes.append(outcome)
            }
        }

        for outcome in outcomes { apply(outcome) }
        history.record(outcomes: outcomes, accounts: accounts)
        isRefreshing = false
        refreshingAccountIDs = []
        evaluateQuotaAlerts()
        persist()
    }

    func refresh(_ account: Account) async {
        guard !refreshingAccountIDs.contains(account.id) else { return }
        if pendingSyncAccountIDs.contains(account.id) {
            // 凭证可能刚由 iCloud 钥匙串送达，再查一次；仍未到达就不发起请求。
            refreshPendingSyncState()
            guard !pendingSyncAccountIDs.contains(account.id) else { return }
        }
        refreshingAccountIDs.insert(account.id)
        let outcome = await QuotaRefreshEngine.fetch(account: account)
        apply(outcome)
        history.record(outcomes: [outcome], accounts: accounts)
        refreshingAccountIDs.remove(account.id)
        evaluateQuotaAlerts()
        persist()
    }

    /// 每次成功刷新后检查所有账号窗口；去重与设置读取都在 evaluator 内完成。
    /// 实时活动与通知共用同一个触发点，但各自维护去重状态。
    private func evaluateQuotaAlerts() {
        let alerts = QuotaAlertEvaluator().pendingAlerts(accounts: accounts, snapshots: snapshots)
        if !alerts.isEmpty {
            QuotaNotificationService.shared.deliver(alerts)
        }
        Task {
            await QuotaLiveActivityController.shared.sync(
                accounts: accounts,
                snapshots: snapshots,
                displayMode: displayMode
            )
        }
    }

    private func apply(_ outcome: QuotaRefreshEngine.Outcome) {
        let snapshot = QuotaRefreshEngine.snapshot(for: outcome, existing: snapshots[outcome.accountID])
        snapshots[outcome.accountID] = snapshot
        if case .success(let result) = outcome.result {
            if let refreshed = result.refreshedCredential {
                try? KeychainStore.save(refreshed, for: outcome.accountID, profile: iCloud.profile)
            }
        }
    }

    // MARK: - 账号管理

    @discardableResult
    func addAccount(
        provider: ProviderID,
        name: String,
        credential: CredentialRecord,
        configuration: AccountConfiguration
    ) throws -> Account {
        let account = Account(
            provider: provider,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            configuration: configuration
        )
        try KeychainStore.save(credential, for: account.id, profile: iCloud.profile)
        accounts.append(account)
        selectedAccountID = account.id
        persist()
        return account
    }

    func rename(_ account: Account, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index].name = trimmed
        persist()
    }

    func delete(_ account: Account) throws {
        // 同时删除本机与同步条目，让删除动作传播到其他设备。
        try KeychainStore.delete(for: account.id)
        accounts.removeAll { $0.id == account.id }
        snapshots[account.id] = nil
        pendingSyncAccountIDs.remove(account.id)
        history.deleteSamples(accountID: account.id)
        if selectedAccountID == account.id {
            selectedAccountID = accounts.first?.id
        }
        persist()
    }

    func replaceCredential(_ credential: CredentialRecord, for account: Account) throws {
        try KeychainStore.save(credential, for: account.id, profile: iCloud.profile)
        pendingSyncAccountIDs.remove(account.id)
        persist()
    }

    // MARK: - iCloud 同步

    func isPendingSync(_ account: Account) -> Bool {
        pendingSyncAccountIDs.contains(account.id)
    }

    /// 切换 iCloud 同步；失败时保持原状态并给出提示。
    func setICloudSyncEnabled(_ enabled: Bool) {
        syncErrorMessage = nil
        do {
            var merged = accounts
            if enabled, let index = try? iCloud.readIndex() {
                // 开启时把其他设备已同步的账号并进来，保留本机离线期间新增的账号。
                let known = Set(accounts.map(\.id))
                merged.append(contentsOf: index.accounts.filter { !known.contains($0.id) })
            }
            try iCloud.setEnabled(enabled, accounts: merged)
            if enabled {
                applyAccounts(merged)
            }
            refreshPendingSyncState()
            persist()
        } catch {
            syncErrorMessage = error.localizedDescription
            refreshPendingSyncState()
        }
    }

    /// 从本地持久化重新载入账号与快照。
    /// App Intent（控制中心/Siri）在 App 进程内刷新后写入磁盘，内存状态需要同步，避免界面停留在旧数据。
    func reloadFromPersistence() {
        guard !isRefreshing else { return }
        let state = persistence.load()
        guard !state.accounts.isEmpty else { return }
        accounts = state.accounts
        snapshots = Dictionary(uniqueKeysWithValues: state.snapshots.map { ($0.accountID, $0) })
        if let selectedAccountID, !accounts.contains(where: { $0.id == selectedAccountID }) {
            self.selectedAccountID = accounts.first?.id
        }
        refreshPendingSyncState()
    }

    /// App 回到前台时重新读取同步索引，接收新设备或另一台设备送达的账号。
    func handleBecameActive() {
        reloadFromPersistence()
        guard iCloud.isEnabled else { return }
        iCloud.refreshAvailability()
        guard iCloud.isEnabled else {
            refreshPendingSyncState()
            return
        }
        if applySyncedIndexIfAvailable() {
            persist()
        }
        refreshPendingSyncState()
    }

    /// 同步索引是账号列表的权威来源；读不到时继续使用本地镜像。
    @discardableResult
    private func applySyncedIndexIfAvailable() -> Bool {
        guard let index = try? iCloud.readIndex() else { return false }
        applyAccounts(index.accounts)
        return true
    }

    private func applyAccounts(_ newAccounts: [Account]) {
        accounts = newAccounts
        let ids = Set(accounts.map(\.id))
        snapshots = snapshots.filter { ids.contains($0.key) }
        if let selectedAccountID, !ids.contains(selectedAccountID) {
            self.selectedAccountID = accounts.first?.id
        }
    }

    private func refreshPendingSyncState() {
        #if DEBUG
        // 仅用于 UI 截图：模拟索引已到、凭证尚未送达。
        if ProcessInfo.processInfo.arguments.contains("--simulate-pending-sync") {
            pendingSyncAccountIDs = Set(accounts.map(\.id))
            return
        }
        #endif
        pendingSyncAccountIDs = iCloud.accountsMissingCredential(in: accounts)
    }

    // MARK: - 持久化

    private func persist() {
        persistence.save(
            PersistedState(
                accounts: accounts,
                snapshots: Array(snapshots.values),
                selectedAccountID: selectedAccountID,
                schemaVersion: PersistedState.currentSchemaVersion
            )
        )
        writeWidgetSnapshot()

        guard iCloud.isEnabled else { return }
        do {
            try iCloud.writeIndex(AccountIndex(accounts: accounts))
            syncErrorMessage = nil
        } catch {
            syncErrorMessage = String(localized: "账号索引同步失败：\(error.localizedDescription)")
        }
    }

    /// 写入小组件快照后立即推送到手表；快照只含展示字段。
    private func writeWidgetSnapshot() {
        let snapshot = widgetWriter.write(accounts: accounts, snapshots: snapshots, displayMode: displayMode)
        WatchSyncController.shared.push(snapshot)
    }

}
