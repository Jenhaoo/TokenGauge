import Foundation

/// iPhone → Watch 的应用上下文载荷。
/// 只包含非机密展示快照；WatchConnectivity 的 property list 字段为版本号、快照 JSON 与发送时间。
struct WatchSyncPayload: Codable, Hashable, Sendable {
    static let currentVersion = 1
    static let requestKey = "request"
    static let refreshRequest = "refresh"

    var version: Int
    var snapshot: WidgetSnapshot
    var sentAt: Date

    init(snapshot: WidgetSnapshot, sentAt: Date = .now) {
        version = Self.currentVersion
        self.snapshot = snapshot
        self.sentAt = sentAt
    }

    /// WCSession.updateApplicationContext 接受的 property list 字典。
    var applicationContext: [String: Any] {
        var context: [String: Any] = [
            "v": version,
            "sentAt": sentAt
        ]
        if let data = try? WidgetSnapshotStore.encode(snapshot) {
            context["snapshot"] = data
        }
        return context
    }

    /// 解析收到的应用上下文；版本不符、字段缺失或快照损坏时返回 nil。
    init?(applicationContext: [String: Any]) {
        guard let version = applicationContext["v"] as? Int,
              version == Self.currentVersion,
              let data = applicationContext["snapshot"] as? Data,
              let snapshot = try? WidgetSnapshotStore.decode(data),
              let sentAt = applicationContext["sentAt"] as? Date
        else { return nil }
        self.version = version
        self.snapshot = snapshot
        self.sentAt = sentAt
    }
}
