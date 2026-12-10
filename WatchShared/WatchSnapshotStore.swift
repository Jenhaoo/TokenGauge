import Foundation
import Security

/// 手表端本地缓存：App Group 容器优先，Keychain 共享条目降级。
/// App 与复杂功能共用同一实现；读写失败静默返回 nil，界面显示「打开 iPhone 刷新」。
enum WatchSnapshotStore {
    static func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? WidgetSnapshotStore.encode(snapshot) else { return }
        if let directory = appGroupDirectory {
            write(data, to: directory)
        }
        saveToKeychain(data)
    }

    static func load() -> WidgetSnapshot? {
        if let directory = appGroupDirectory,
           let data = try? Data(contentsOf: directory.appendingPathComponent(WatchShared.snapshotFileName)),
           let snapshot = try? WidgetSnapshotStore.decode(data) {
            return snapshot
        }
        for group in keychainAccessGroups {
            if let data = readFromKeychain(accessGroup: group),
               let snapshot = try? WidgetSnapshotStore.decode(data) {
                return snapshot
            }
        }
        return nil
    }

    // MARK: - App Group

    private static var appGroupDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WatchShared.appGroupIdentifier)
    }

    private static func write(_ data: Data, to directory: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent(WatchShared.snapshotFileName), options: .atomic)
        } catch {
            // 容器不可写时静默降级到 Keychain。
        }
    }

    // MARK: - Keychain

    /// 优先使用 Info.plist 中由 $(AppIdentifierPrefix) 展开的实际访问组，再退回不带前缀的组。
    private static var keychainAccessGroups: [String] {
        var groups: [String] = []
        if let configured = Bundle.main.object(forInfoDictionaryKey: "TokenGaugeKeychainAccessGroup") as? String,
           !configured.isEmpty,
           !configured.contains("$(") {
            groups.append(configured)
        }
        if !groups.contains(WatchShared.keychainAccessGroupSuffix) {
            groups.append(WatchShared.keychainAccessGroupSuffix)
        }
        return groups
    }

    private static func baseQuery(accessGroup: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: WatchShared.keychainService,
            kSecAttrAccount as String: WatchShared.keychainAccount,
            kSecAttrAccessGroup as String: accessGroup
        ]
    }

    private static func saveToKeychain(_ data: Data) {
        for group in keychainAccessGroups {
            var query = baseQuery(accessGroup: group)
            SecItemDelete(query as CFDictionary)
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    private static func readFromKeychain(accessGroup: String) -> Data? {
        var query = baseQuery(accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
}
