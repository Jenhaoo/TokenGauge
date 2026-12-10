import Foundation
import Observation
import UserNotifications

/// 通知权限来源，便于在测试中替换系统授权。
protocol NotificationAuthorizing: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async -> Bool
}

struct SystemNotificationAuthorizer: NotificationAuthorizing {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}

/// 设置页「额度预警」开关：只有拿到通知权限后才保持开启。
@MainActor
@Observable
final class QuotaNotificationSettings {
    static let permissionDeniedMessage = String(localized: "请在系统设置中开启通知")

    private let defaults: UserDefaults
    private let authorizer: any NotificationAuthorizing

    private(set) var isEnabled: Bool
    private(set) var permissionMessage: String?

    init(
        defaults: UserDefaults = .standard,
        authorizer: any NotificationAuthorizing = SystemNotificationAuthorizer()
    ) {
        self.defaults = defaults
        self.authorizer = authorizer
        isEnabled = defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled)
    }

    /// 打开时请求通知权限；被拒绝则不写入开关并给出提示。
    func setEnabled(_ enabled: Bool) async {
        guard enabled else {
            isEnabled = false
            permissionMessage = nil
            defaults.set(false, forKey: SettingsKeys.quotaAlertsEnabled)
            return
        }

        var status = await authorizer.authorizationStatus()
        if status == .notDetermined {
            status = await authorizer.requestAuthorization() ? .authorized : .denied
        }

        switch status {
        case .authorized, .provisional, .ephemeral:
            isEnabled = true
            permissionMessage = nil
            defaults.set(true, forKey: SettingsKeys.quotaAlertsEnabled)
        default:
            isEnabled = false
            permissionMessage = Self.permissionDeniedMessage
            defaults.set(false, forKey: SettingsKeys.quotaAlertsEnabled)
        }
    }
}
