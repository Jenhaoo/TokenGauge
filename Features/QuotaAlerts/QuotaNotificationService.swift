import UIKit
import UserNotifications

/// 投递本地通知，并在前台展示横幅、处理点击深链接。
@MainActor
final class QuotaNotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = QuotaNotificationService()
    nonisolated static let accountIDKey = "accountID"

    private let center: UNUserNotificationCenter
    private var didStart = false

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    /// 必须在前台代理生效前调用；多次调用无副作用。
    func start() {
        guard !didStart else { return }
        didStart = true
        center.delegate = self
    }

    func deliver(_ alerts: [QuotaAlert], now: Date = .now) {
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body(now: now)
            content.sound = .default
            content.userInfo = [Self.accountIDKey: alert.accountID.uuidString]
            let request = UNNotificationRequest(identifier: alert.dedupKey, content: content, trigger: nil)
            center.add(request)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let value = response.notification.request.content.userInfo[Self.accountIDKey] as? String,
              let accountID = UUID(uuidString: value)
        else { return }
        let url = WidgetShared.DeepLink.account(accountID)
        await MainActor.run {
            UIApplication.shared.open(url)
        }
    }
}
