import Foundation
import Observation

/// 对 Keychain 的最小抽象，测试可注入内存实现。
protocol KeychainStoring {
    func isSynchronizableAvailable() -> Bool
    func readCredential(for accountID: UUID) throws -> CredentialRecord?
    func writeCredential(_ credential: CredentialRecord, for accountID: UUID, profile: KeychainProfile) throws
    func deleteCredential(for accountID: UUID, profile: KeychainProfile?) throws
    func readIndex() throws -> AccountIndex?
    func writeIndex(_ index: AccountIndex, profile: KeychainProfile) throws
    func deleteIndex() throws
}

struct SystemKeychain: KeychainStoring {
    func isSynchronizableAvailable() -> Bool {
        KeychainStore.isSynchronizableAvailable()
    }

    func readCredential(for accountID: UUID) throws -> CredentialRecord? {
        try KeychainStore.credential(for: accountID)
    }

    func writeCredential(_ credential: CredentialRecord, for accountID: UUID, profile: KeychainProfile) throws {
        try KeychainStore.save(credential, for: accountID, profile: profile)
    }

    func deleteCredential(for accountID: UUID, profile: KeychainProfile?) throws {
        try KeychainStore.delete(for: accountID, profile: profile)
    }

    func readIndex() throws -> AccountIndex? {
        try KeychainStore.readIndex()
    }

    func writeIndex(_ index: AccountIndex, profile: KeychainProfile) throws {
        try KeychainStore.saveIndex(index, profile: profile)
    }

    func deleteIndex() throws {
        try KeychainStore.deleteIndex()
    }
}

enum ICloudSyncError: LocalizedError, Equatable {
    static let unavailableMessage = String(localized: "请在系统设置中开启 iCloud 钥匙串")

    case unavailable
    case migrationFailed([String])
    case indexFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            Self.unavailableMessage
        case .migrationFailed(let messages):
            String(localized: "部分账号迁移失败，已保留原凭证：\(messages.joined(separator: String(localized: "；")))")
        case .indexFailed(let message):
            String(localized: "账号索引同步失败：\(message)")
        }
    }
}

/// iCloud 钥匙串同步开关、凭证迁移与可用性检测。
///
/// 不使用任何需要描述文件的 iCloud 权限：同步条目只是普通 Keychain 项，
/// 由 iCloud 钥匙串端到端加密。因此只有签名身份相同（同一钥匙串访问组）
/// 的设备才能看到彼此的数据。
@MainActor
@Observable
final class ICloudSyncController {
    enum Availability: Equatable {
        case available
        case unavailable

        var isAvailable: Bool { self == .available }
    }

    private let defaults: UserDefaults
    private let keychain: any KeychainStoring

    private(set) var isEnabled: Bool
    private(set) var availability: Availability

    /// 当前写入凭证应使用的属性组合。
    var profile: KeychainProfile { isEnabled ? .synchronized : .localOnly }

    init(defaults: UserDefaults = .standard, keychain: any KeychainStoring = SystemKeychain()) {
        self.defaults = defaults
        self.keychain = keychain
        let available = keychain.isSynchronizableAvailable()
        availability = available ? .available : .unavailable
        isEnabled = available && defaults.bool(forKey: SettingsKeys.iCloudSyncEnabled)
        if !available {
            defaults.set(false, forKey: SettingsKeys.iCloudSyncEnabled)
        }
    }

    /// 重新探测可用性。不可用时无法开启同步，开关保持关闭。
    func refreshAvailability() {
        availability = keychain.isSynchronizableAvailable() ? .available : .unavailable
        if availability == .unavailable, isEnabled {
            isEnabled = false
            defaults.set(false, forKey: SettingsKeys.iCloudSyncEnabled)
        }
    }

    /// 切换同步。凭证逐账号迁移：读取旧条目 → 写入新属性 → 删除旧条目。
    /// 任一账号失败时回滚已迁移的账号并抛出错误，绝不半迁移后静默开启。
    func setEnabled(_ enabled: Bool, accounts: [Account]) throws {
        guard enabled != isEnabled else { return }

        if enabled {
            refreshAvailability()
            guard availability.isAvailable else { throw ICloudSyncError.unavailable }
        }

        let target: KeychainProfile = enabled ? .synchronized : .localOnly
        let current: KeychainProfile = enabled ? .localOnly : .synchronized
        let result = migrate(accounts: accounts, from: current, to: target)

        guard result.failures.isEmpty else {
            rollback(result.migrated, from: target, to: current)
            throw ICloudSyncError.migrationFailed(Array(result.failures.values))
        }

        do {
            if enabled {
                try keychain.writeIndex(AccountIndex(accounts: accounts), profile: .synchronized)
            } else {
                try keychain.deleteIndex()
            }
        } catch {
            rollback(result.migrated, from: target, to: current)
            throw ICloudSyncError.indexFailed(error.localizedDescription)
        }

        isEnabled = enabled
        defaults.set(enabled, forKey: SettingsKeys.iCloudSyncEnabled)
    }

    func readIndex() throws -> AccountIndex? {
        try keychain.readIndex()
    }

    func writeIndex(_ index: AccountIndex) throws {
        try keychain.writeIndex(index, profile: .synchronized)
    }

    /// 同步开启时，索引里已出现但凭证尚未送达的账号。
    func accountsMissingCredential(in accounts: [Account]) -> Set<UUID> {
        guard isEnabled else { return [] }
        var pending: Set<UUID> = []
        for account in accounts {
            if (try? keychain.readCredential(for: account.id)) == nil {
                pending.insert(account.id)
            }
        }
        return pending
    }

    /// `--reset-state` 时把本机开关恢复为关闭。
    func resetLocalPreference() {
        isEnabled = false
        defaults.set(false, forKey: SettingsKeys.iCloudSyncEnabled)
    }

    // MARK: - 迁移

    private struct MigrationResult {
        var migrated: [UUID]
        var failures: [UUID: String]
    }

    private func migrate(
        accounts: [Account],
        from current: KeychainProfile,
        to target: KeychainProfile
    ) -> MigrationResult {
        guard current != target else {
            return MigrationResult(migrated: [], failures: [:])
        }

        var migrated: [UUID] = []
        var failures: [UUID: String] = [:]

        for account in accounts {
            do {
                // 读取始终走 Any；此刻通常只有旧属性条目。
                guard let credential = try keychain.readCredential(for: account.id) else {
                    continue
                }
                try keychain.writeCredential(credential, for: account.id, profile: target)
                do {
                    try keychain.deleteCredential(for: account.id, profile: current)
                } catch {
                    // 删除旧条目失败：清掉刚写入的新条目，保留旧条目。
                    try? keychain.deleteCredential(for: account.id, profile: target)
                    throw error
                }
                migrated.append(account.id)
            } catch {
                failures[account.id] = error.localizedDescription
            }
        }

        return MigrationResult(migrated: migrated, failures: failures)
    }

    private func rollback(_ ids: [UUID], from target: KeychainProfile, to current: KeychainProfile) {
        for id in ids {
            guard let credential = try? keychain.readCredential(for: id) else { continue }
            try? keychain.writeCredential(credential, for: id, profile: current)
            try? keychain.deleteCredential(for: id, profile: target)
        }
    }
}
