import Foundation

/// 手表端共享常量。App Group 属于同一设备内的共享容器，与 iPhone 端互相独立。
enum WatchShared {
    /// 手表 App 与复杂功能共享的容器；与 iOS 的 group.com.aiciz.tokengauge 不同。
    static let appGroupIdentifier = "group.com.aiciz.tokengauge.watch"
    static let snapshotFileName = "watch-snapshot.json"

    /// Keychain 降级：两侧使用同一个 service/account 与访问组。
    static let keychainService = "com.aiciz.tokengauge.watch.snapshot"
    static let keychainAccount = "snapshot"
    static let keychainAccessGroupSuffix = "com.aiciz.tokengauge.watch.shared"

    /// 深链接：`tokengauge://account/<uuid>`。与 iOS 共用 scheme，但只由手表 App 解析。
    enum DeepLink {
        static let scheme = "tokengauge"

        static func account(_ id: UUID) -> URL {
            URL(string: "\(scheme)://account/\(id.uuidString)")!
        }

        static var dashboard: URL {
            URL(string: "\(scheme)://dashboard")!
        }

        static func accountID(from url: URL) -> UUID? {
            guard url.scheme == scheme, url.host == "account" else { return nil }
            return UUID(uuidString: url.lastPathComponent)
        }
    }
}
