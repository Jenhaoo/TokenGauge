import Foundation
import Security

/// 写入 Keychain 时采用的属性组合。
enum KeychainProfile: Sendable, Hashable {
    /// 仅本机可用：`AfterFirstUnlockThisDeviceOnly`，不参与 iCloud 同步。
    case localOnly
    /// 通过 iCloud 钥匙串同步：`AfterFirstUnlock`（`ThisDeviceOnly` 与同步互斥）。
    case synchronized

    var isSynchronizable: Bool { self == .synchronized }

    var accessibility: CFString {
        isSynchronizable
            ? kSecAttrAccessibleAfterFirstUnlock
            : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    }
}

/// 所有凭证只存放在 Keychain：每个账号一条，另有一条账号索引。
/// 读取一律带 `kSecAttrSynchronizableAny`，否则同步条目不可见。
enum KeychainStore {
    static let service = "com.aiciz.tokengauge.credentials"
    static let indexAccount = "accounts-index"
    private static let probeService = "com.aiciz.tokengauge.sync-probe"

    enum KeychainError: LocalizedError {
        case status(OSStatus)
        case encoding

        var errorDescription: String? {
            switch self {
            case .status(let status):
                String(localized: "钥匙串操作失败（\(status)）")
            case .encoding:
                String(localized: "无法读写凭证数据")
            }
        }
    }

    // MARK: - 凭证

    static func credential(for accountID: UUID) throws -> CredentialRecord? {
        guard let data = try readData(account: accountID.uuidString) else { return nil }
        do {
            return try JSONDecoder().decode(CredentialRecord.self, from: data)
        } catch {
            throw KeychainError.encoding
        }
    }

    static func save(
        _ credential: CredentialRecord,
        for accountID: UUID,
        profile: KeychainProfile = .localOnly
    ) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(credential)
        } catch {
            throw KeychainError.encoding
        }
        try write(data, account: accountID.uuidString, profile: profile)
    }

    /// `profile` 为 nil 时同时删除本机与同步条目，让删除动作可以传播到其他设备。
    static func delete(for accountID: UUID, profile: KeychainProfile? = nil) throws {
        try deleteItem(account: accountID.uuidString, profile: profile)
    }

    static func deleteAll() throws {
        try deleteItem(account: nil, profile: nil)
    }

    // MARK: - 账号索引

    static func readIndex() throws -> AccountIndex? {
        guard let data = try readData(account: indexAccount) else { return nil }
        do {
            return try JSONDecoder().decode(AccountIndex.self, from: data)
        } catch {
            throw KeychainError.encoding
        }
    }

    static func saveIndex(_ index: AccountIndex, profile: KeychainProfile) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(index)
        } catch {
            throw KeychainError.encoding
        }
        try write(data, account: indexAccount, profile: profile)
    }

    static func deleteIndex() throws {
        try deleteItem(account: indexAccount, profile: nil)
    }

    // MARK: - 可用性

    /// 用一条临时同步条目探测当前环境是否允许写入同步凭证。
    /// 签名身份缺少钥匙串访问组、设备未登录 iCloud 或未开启 iCloud 钥匙串时会失败。
    static func isSynchronizableAvailable() -> Bool {
        let identifier = UUID().uuidString
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: probeService,
            kSecAttrAccount as String: identifier,
            kSecValueData as String: Data([0x00]),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecAttrSynchronizable as String: kCFBooleanTrue as Any
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        try? deleteItem(account: identifier, service: probeService, profile: nil)
        return status == errSecSuccess || status == errSecDuplicateItem
    }

    // MARK: - 查询构造（测试可直接检查）

    /// 任何读取都必须带 `kSecAttrSynchronizableAny`。
    static func readQuery(account: String, service: String = service) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
        ]
    }

    static func writeAttributes(profile: KeychainProfile) -> [String: Any] {
        [
            kSecAttrAccessible as String: profile.accessibility,
            kSecAttrSynchronizable as String: profile.isSynchronizable
        ]
    }

    static func profileQuery(
        account: String,
        service: String = service,
        profile: KeychainProfile
    ) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: profile.isSynchronizable
        ]
    }

    // MARK: - 底层

    private static func readData(account: String, service: String = service) throws -> Data? {
        var query = readQuery(account: account, service: service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            return item as? Data
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.status(status)
        }
    }

    private static func write(_ data: Data, account: String, service: String = service, profile: KeychainProfile) throws {
        let query = profileQuery(account: account, service: service, profile: profile)
        var attributes = writeAttributes(profile: profile)
        attributes[kSecValueData as String] = data

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw KeychainError.status(updateStatus)
        }

        var addQuery = query
        addQuery.merge(attributes) { _, new in new }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.status(addStatus)
        }
    }

    /// `account` 为 nil 时清除该 service 下的全部条目。
    private static func deleteItem(
        account: String?,
        service: String = service,
        profile: KeychainProfile?
    ) throws {
        if let profile {
            try deleteOne(account: account, service: service, profile: profile)
        } else {
            try deleteOne(account: account, service: service, profile: .localOnly)
            try deleteOne(account: account, service: service, profile: .synchronized)
        }
    }

    private static func deleteOne(account: String?, service: String, profile: KeychainProfile) throws {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: profile.isSynchronizable
        ]
        if let account {
            query[kSecAttrAccount as String] = account
        }
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.status(status)
        }
    }
}
