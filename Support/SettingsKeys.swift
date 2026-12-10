import Foundation

enum SettingsKeys {
    static let lockOnLaunch = "lockOnLaunch"
    /// iCloud 钥匙串同步开关。属于本机偏好，本身不参与同步。
    static let iCloudSyncEnabled = "iCloudSyncEnabled"
    /// 额度预警总开关与阈值（70/80/90/95）。只保存在本机。
    static let quotaAlertsEnabled = "quotaAlertsEnabled"
    static let quotaAlertThreshold = "quotaAlertThreshold"
    /// 锁屏与灵动岛的额度实时活动开关，默认开启。
    static let quotaLiveActivityEnabled = "quotaLiveActivityEnabled"
    /// 后台刷新开关与间隔（分钟），默认开启、60 分钟。
    static let backgroundRefreshEnabled = "backgroundRefreshEnabled"
    static let backgroundRefreshInterval = "backgroundRefreshInterval"
    /// 额度显示口径：已用 / 剩余。只保存在本机。
    static let quotaDisplayMode = QuotaDisplayMode.storageKey
}
