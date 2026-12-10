import Foundation
import Observation

/// 模型列表的折叠状态。供应商分组默认展开、账号分组默认收起；
/// 用户改动会按供应商 id / 账号 id 写入 UserDefaults，重启后保留。
@MainActor
@Observable
final class CollapseStateStore {
    enum Scope: Hashable {
        case provider(ProviderID)
        case account(UUID)
    }

    private enum Key {
        static let providers = "modelCollapse.providers"
        static let accounts = "modelCollapse.accounts"
    }

    private let defaults: UserDefaults
    private var providerState: [String: Bool]
    private var accountState: [String: Bool]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        providerState = Self.decode(defaults.data(forKey: Key.providers))
        accountState = Self.decode(defaults.data(forKey: Key.accounts))
    }

    /// 清除保存的折叠状态，供 `--reset-state` 使用。
    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: Key.providers)
        defaults.removeObject(forKey: Key.accounts)
    }

    /// 搜索或供应商筛选时传 `browsing: true`，忽略保存的折叠状态并强制展开。
    func isExpanded(_ scope: Scope, browsing: Bool = false) -> Bool {
        if browsing { return true }
        switch scope {
        case .provider(let provider):
            return providerState[provider.rawValue] ?? true
        case .account(let id):
            return accountState[id.uuidString] ?? false
        }
    }

    func setExpanded(_ expanded: Bool, for scope: Scope) {
        switch scope {
        case .provider(let provider):
            providerState[provider.rawValue] = expanded
            defaults.set(Self.encode(providerState), forKey: Key.providers)
        case .account(let id):
            accountState[id.uuidString] = expanded
            defaults.set(Self.encode(accountState), forKey: Key.accounts)
        }
    }

    func toggle(_ scope: Scope) {
        setExpanded(!isExpanded(scope), for: scope)
    }

    /// 工具栏的“全部展开 / 全部收起”。
    func setAll(expanded: Bool, providers: [ProviderID], accounts: [UUID]) {
        for provider in providers {
            providerState[provider.rawValue] = expanded
        }
        for id in accounts {
            accountState[id.uuidString] = expanded
        }
        defaults.set(Self.encode(providerState), forKey: Key.providers)
        defaults.set(Self.encode(accountState), forKey: Key.accounts)
    }

    func areAllExpanded(providers: [ProviderID], accounts: [UUID]) -> Bool {
        providers.allSatisfy { providerState[$0.rawValue] ?? true }
            && accounts.allSatisfy { accountState[$0.uuidString] ?? false }
    }

    private static func decode(_ data: Data?) -> [String: Bool] {
        guard let data,
              let value = try? JSONDecoder().decode([String: Bool].self, from: data)
        else { return [:] }
        return value
    }

    private static func encode(_ value: [String: Bool]) -> Data? {
        try? JSONEncoder().encode(value)
    }
}
