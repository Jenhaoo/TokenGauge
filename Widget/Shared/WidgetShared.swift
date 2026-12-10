import Foundation

/// App 与小组件共享的常量。App Group 需要两侧签名都保留该授权。
enum WidgetShared {
    static let appGroupIdentifier = "group.com.aiciz.tokengauge"
    static let snapshotKey = "widget.snapshot.v1"
    /// 快照超过 2 小时未更新时，小组件显示“打开 App”提示而不是旧数字。
    static let staleInterval: TimeInterval = 2 * 60 * 60
    /// 时间线最长刷新间隔：30 分钟。
    static let reloadInterval: TimeInterval = 30 * 60
    /// 中等尺寸最多展示的账号数。
    static let mediumAccountLimit = 3

    /// 小组件深链接：`tokengauge://account/<uuid>` 或 `tokengauge://dashboard`。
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
