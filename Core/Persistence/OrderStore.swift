import Foundation
import Observation

/// 仪表盘与模型页共享的供应商、账号显示顺序。
/// 属于本机界面偏好，只写入 UserDefaults，不参与 iCloud 或 App Group 同步。
@MainActor
@Observable
final class OrderStore {
    /// 编辑模式下的扁平行：供应商标题行与账号行。
    enum Entry: Identifiable {
        case provider(ProviderID)
        case account(Account)

        var id: String {
            switch self {
            case .provider(let provider): "provider-\(provider.rawValue)"
            case .account(let account): "account-\(account.id.uuidString)"
            }
        }
    }

    private struct PersistedOrder: Codable {
        var providers: [ProviderID]
        var accounts: [String: [UUID]]
    }

    private enum Key {
        static let order = "displayOrder"
    }

    private let defaults: UserDefaults
    private(set) var providerOrder: [ProviderID]
    private(set) var accountOrder: [ProviderID: [UUID]]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let persisted = Self.load(from: defaults)
        providerOrder = persisted?.providers ?? []
        accountOrder = Self.decodeAccounts(persisted?.accounts ?? [:])
    }

    /// 清除保存的顺序，供 `--reset-state` 使用。
    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: Key.order)
    }

    /// 设置页「恢复默认排序」。
    func resetToDefault() {
        providerOrder = []
        accountOrder = [:]
        defaults.removeObject(forKey: Key.order)
    }

    // MARK: - 解析

    /// 供应商按保存顺序排列；未记录过的供应商按注册表顺序追加到末尾。
    func orderedProviders(from providers: [ProviderID]) -> [ProviderID] {
        let present = Set(providers)
        var result = providerOrder.filter { present.contains($0) }
        let placed = Set(result)
        for provider in ProviderID.allCases where present.contains(provider) && !placed.contains(provider) {
            result.append(provider)
        }
        return result
    }

    /// 账号按保存顺序排列；未记录过的账号保持传入顺序追加到末尾。
    func orderedAccounts(_ accounts: [Account], provider: ProviderID) -> [Account] {
        let scoped = accounts.filter { $0.provider == provider }
        let order = accountOrder[provider] ?? []
        var remaining = Dictionary(uniqueKeysWithValues: scoped.map { ($0.id, $0) })
        var result: [Account] = []
        result.reserveCapacity(scoped.count)
        for id in order {
            if let account = remaining.removeValue(forKey: id) {
                result.append(account)
            }
        }
        for account in scoped where remaining[account.id] != nil {
            result.append(account)
        }
        return result
    }

    // MARK: - 移动

    @discardableResult
    func moveProviders(fromOffsets source: IndexSet, toOffset destination: Int, in providers: [ProviderID]) -> Bool {
        let resolved = orderedProviders(from: providers)
        guard Self.isValidMove(source: source, destination: destination, count: resolved.count) else { return false }
        providerOrder = Self.moving(resolved, fromOffsets: source, toOffset: destination)
        persist()
        return true
    }

    /// 账号只能在所属供应商内移动；跨供应商的请求直接拒绝。
    @discardableResult
    func moveAccounts(
        fromOffsets source: IndexSet,
        toOffset destination: Int,
        in accounts: [Account],
        provider: ProviderID
    ) -> Bool {
        guard accounts.allSatisfy({ $0.provider == provider }) else { return false }
        let resolved = orderedAccounts(accounts, provider: provider)
        guard Self.isValidMove(source: source, destination: destination, count: resolved.count) else { return false }
        accountOrder[provider] = Self.moving(resolved, fromOffsets: source, toOffset: destination).map(\.id)
        persist()
        return true
    }

    /// 编辑模式下的扁平列表移动：供应商行移动整个分组，账号行只在所属供应商内移动。
    @discardableResult
    func move(in entries: [Entry], fromOffsets source: IndexSet, toOffset destination: Int) -> Bool {
        guard source.count == 1, let sourceIndex = source.first,
              sourceIndex >= 0, sourceIndex < entries.count,
              destination >= 0, destination <= entries.count
        else { return false }

        switch entries[sourceIndex] {
        case .provider(let provider):
            return moveProviderEntry(provider, in: entries, to: destination)
        case .account(let account):
            return moveAccountEntry(account, in: entries, to: destination)
        }
    }

    private func moveProviderEntry(_ provider: ProviderID, in entries: [Entry], to destination: Int) -> Bool {
        let providers = Self.providers(in: entries)
        guard let from = providers.firstIndex(of: provider) else { return false }

        let offset: Int
        if destination >= entries.count {
            offset = providers.count
        } else {
            let target = Self.provider(of: entries[destination])
            guard target != provider, let to = providers.firstIndex(of: target) else { return false }
            offset = to
        }
        guard offset != from, offset != from + 1 else { return false }
        return moveProviders(fromOffsets: IndexSet(integer: from), toOffset: offset, in: providers)
    }

    private func moveAccountEntry(_ account: Account, in entries: [Entry], to destination: Int) -> Bool {
        let provider = account.provider
        let providerAccounts = entries.compactMap { entry -> Account? in
            guard case .account(let candidate) = entry, candidate.provider == provider else { return nil }
            return candidate
        }
        guard let from = providerAccounts.firstIndex(where: { $0.id == account.id }) else { return false }

        let targetIndex: Int
        if destination >= entries.count {
            // 列表末尾：只有最后一行仍属于同一供应商时才允许。
            guard let last = entries.last, Self.provider(of: last) == provider else { return false }
            targetIndex = providerAccounts.count
        } else if case .account(let next) = entries[destination], next.provider == provider {
            guard let index = providerAccounts.firstIndex(where: { $0.id == next.id }) else { return false }
            targetIndex = index
        } else if case .provider(let nextProvider) = entries[destination], nextProvider == provider {
            targetIndex = 0
        } else if destination > 0,
                  case .account(let previous) = entries[destination - 1],
                  previous.provider == provider {
            // 落在本供应商最后一个账号之后、下一个供应商标题之前。
            guard let index = providerAccounts.firstIndex(where: { $0.id == previous.id }) else { return false }
            targetIndex = index + 1
        } else {
            // 跨供应商移动一律拒绝。
            return false
        }

        guard targetIndex != from else { return false }
        return moveAccounts(
            fromOffsets: IndexSet(integer: from),
            toOffset: targetIndex,
            in: providerAccounts,
            provider: provider
        )
    }

    private static func provider(of entry: Entry) -> ProviderID {
        switch entry {
        case .provider(let provider): provider
        case .account(let account): account.provider
        }
    }

    private static func providers(in entries: [Entry]) -> [ProviderID] {
        var result: [ProviderID] = []
        var seen = Set<ProviderID>()
        for entry in entries {
            let provider = provider(of: entry)
            if seen.insert(provider).inserted {
                result.append(provider)
            }
        }
        return result
    }

    // MARK: - 清理

    /// 删除已经不存在的账号；空分组一并移除。
    func prune(accounts: [Account]) {
        let valid = Set(accounts.map(\.id))
        var updated = accountOrder
        var changed = false
        for (provider, ids) in accountOrder {
            let filtered = ids.filter { valid.contains($0) }
            if filtered.isEmpty {
                updated[provider] = nil
                changed = true
            } else if filtered.count != ids.count {
                updated[provider] = filtered
                changed = true
            }
        }
        guard changed else { return }
        accountOrder = updated
        persist()
    }

    // MARK: - 持久化

    private func persist() {
        let persisted = PersistedOrder(
            providers: providerOrder,
            accounts: Dictionary(uniqueKeysWithValues: accountOrder.map { ($0.key.rawValue, $0.value) })
        )
        guard let data = try? JSONEncoder().encode(persisted) else { return }
        defaults.set(data, forKey: Key.order)
    }

    private static func load(from defaults: UserDefaults) -> PersistedOrder? {
        guard let data = defaults.data(forKey: Key.order) else { return nil }
        return try? JSONDecoder().decode(PersistedOrder.self, from: data)
    }

    private static func decodeAccounts(_ raw: [String: [UUID]]) -> [ProviderID: [UUID]] {
        var result: [ProviderID: [UUID]] = [:]
        for (key, ids) in raw {
            guard let provider = ProviderID(rawValue: key) else { continue }
            result[provider] = ids
        }
        return result
    }

    private static func isValidMove(source: IndexSet, destination: Int, count: Int) -> Bool {
        guard !source.isEmpty, destination >= 0, destination <= count else { return false }
        return source.allSatisfy { $0 >= 0 && $0 < count }
    }

    /// 与 SwiftUI `onMove` 一致：destination 是移除前的目标下标。
    private static func moving<T>(_ elements: [T], fromOffsets source: IndexSet, toOffset destination: Int) -> [T] {
        var result = elements
        let moving = source.sorted().map { result[$0] }
        var insertIndex = destination
        for index in source.sorted(by: >) {
            result.remove(at: index)
            if index < destination { insertIndex -= 1 }
        }
        result.insert(contentsOf: moving, at: insertIndex)
        return result
    }
}
