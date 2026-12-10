import Foundation
import Observation

private struct ModelRefreshOutcome: Sendable {
    var accountID: UUID
    var provider: ProviderID
    var fetchedAt: Date
    var result: Result<[ModelInfo], UsageError>
}

/// 按账号缓存模型目录。启动只读本地缓存，只有缓存超过 24 小时或被手动刷新时才联网。
@MainActor
@Observable
final class ModelCatalogStore {
    static let ttl: TimeInterval = 24 * 60 * 60

    private(set) var catalogs: [UUID: AccountModelCatalog] = [:]
    private(set) var refreshingAccountIDs: Set<UUID> = []

    private let persistence = ModelCatalogPersistence()

    init() {
        if ProcessInfo.processInfo.arguments.contains("--reset-state") {
            persistence.reset()
        }
        catalogs = Dictionary(uniqueKeysWithValues: persistence.load().map { ($0.accountID, $0) })
    }

    // MARK: - 读取

    var isRefreshing: Bool {
        !refreshingAccountIDs.isEmpty
    }

    func catalog(for account: Account) -> AccountModelCatalog? {
        catalogs[account.id]
    }

    func isStale(_ catalog: AccountModelCatalog) -> Bool {
        Date.now.timeIntervalSince(catalog.fetchedAt) > Self.ttl
    }

    func needsRefresh(_ account: Account) -> Bool {
        guard let cached = catalogs[account.id] else { return true }
        return isStale(cached)
    }

    /// 只刷新没有缓存或缓存超过 TTL 的真实账号。
    func refreshStale(_ accounts: [Account]) async {
        await refresh(accounts.filter(needsRefresh))
    }

    func prune(keeping accountIDs: Set<UUID>) {
        let removed = catalogs.keys.filter { !accountIDs.contains($0) }
        guard !removed.isEmpty else { return }
        for id in removed {
            catalogs[id] = nil
        }
        persist()
    }

    // MARK: - 刷新

    func refresh(_ account: Account) async {
        await refresh([account])
    }

    func refresh(_ accounts: [Account]) async {
        let targets = accounts.filter { !refreshingAccountIDs.contains($0.id) }
        guard !targets.isEmpty else { return }

        refreshingAccountIDs.formUnion(targets.map(\.id))
        var outcomes: [ModelRefreshOutcome] = []
        await withTaskGroup(of: ModelRefreshOutcome.self) { group in
            for account in targets {
                group.addTask {
                    await Self.fetch(account)
                }
            }
            for await outcome in group {
                outcomes.append(outcome)
            }
        }

        for outcome in outcomes {
            apply(outcome)
        }
        refreshingAccountIDs.subtract(targets.map(\.id))
        persist()
    }

    nonisolated private static func fetch(_ account: Account) async -> ModelRefreshOutcome {
        let now = Date.now

        do {
            guard let credential = try KeychainStore.credential(for: account.id) else {
                throw UsageError(.invalidCredential, String(localized: "钥匙串中没有该账号的凭证，请删除后重新添加"))
            }
            let models = try await ModelListingRegistry.listing(for: account.provider)
                .fetchModels(account: account, credential: credential)
            return ModelRefreshOutcome(
                accountID: account.id,
                provider: account.provider,
                fetchedAt: now,
                result: .success(models)
            )
        } catch let error as UsageError {
            return ModelRefreshOutcome(
                accountID: account.id,
                provider: account.provider,
                fetchedAt: now,
                result: .failure(error)
            )
        } catch {
            return ModelRefreshOutcome(
                accountID: account.id,
                provider: account.provider,
                fetchedAt: now,
                result: .failure(UsageError(.unavailable, error.localizedDescription))
            )
        }
    }

    private func apply(_ outcome: ModelRefreshOutcome) {
        switch outcome.result {
        case .success(let models):
            catalogs[outcome.accountID] = AccountModelCatalog(
                accountID: outcome.accountID,
                provider: outcome.provider,
                fetchedAt: outcome.fetchedAt,
                models: models,
                issue: nil
            )
        case .failure(let error):
            // 失败不清空上次成功结果，只附加 issue。
            if var existing = catalogs[outcome.accountID] {
                existing.provider = outcome.provider
                existing.issue = UsageIssue(
                    kind: error.kind,
                    message: error.message,
                    occurredAt: outcome.fetchedAt
                )
                catalogs[outcome.accountID] = existing
            } else {
                catalogs[outcome.accountID] = AccountModelCatalog(
                    accountID: outcome.accountID,
                    provider: outcome.provider,
                    fetchedAt: outcome.fetchedAt,
                    models: [],
                    issue: UsageIssue(
                        kind: error.kind,
                        message: error.message,
                        occurredAt: outcome.fetchedAt
                    )
                )
            }
        }
    }

    private func persist() {
        persistence.save(Array(catalogs.values))
    }
}

private struct ModelCatalogPersistence {
    private let fileURL: URL

    init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let folder = base.appendingPathComponent("TokenGauge", isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("models.json")
    }

    func load() -> [AccountModelCatalog] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([AccountModelCatalog].self, from: data)) ?? []
    }

    func save(_ catalogs: [AccountModelCatalog]) {
        guard let data = try? JSONEncoder().encode(catalogs) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    func reset() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
