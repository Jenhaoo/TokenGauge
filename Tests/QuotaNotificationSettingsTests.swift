import UserNotifications
import XCTest
@testable import TokenGauge

private actor StubNotificationAuthorizer: NotificationAuthorizing {
    let status: UNAuthorizationStatus
    let grantsRequest: Bool
    private(set) var requestCount = 0

    init(status: UNAuthorizationStatus, grantsRequest: Bool = true) {
        self.status = status
        self.grantsRequest = grantsRequest
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization() async -> Bool {
        requestCount += 1
        return grantsRequest
    }
}

@MainActor
final class QuotaNotificationSettingsTests: XCTestCase {
    private let suiteName = "QuotaNotificationSettingsTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try super.tearDownWithError()
    }

    func testDeniedPermissionKeepsSwitchOff() async {
        let controller = QuotaNotificationSettings(
            defaults: defaults,
            authorizer: StubNotificationAuthorizer(status: .denied)
        )

        await controller.setEnabled(true)

        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(controller.permissionMessage, "请在系统设置中开启通知")
        XCTAssertFalse(defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled))
    }

    func testGrantedPermissionEnablesAndPersists() async {
        let controller = QuotaNotificationSettings(
            defaults: defaults,
            authorizer: StubNotificationAuthorizer(status: .authorized)
        )

        await controller.setEnabled(true)

        XCTAssertTrue(controller.isEnabled)
        XCTAssertNil(controller.permissionMessage)
        XCTAssertTrue(defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled))
    }

    func testNotDeterminedRequestsPermission() async {
        let authorizer = StubNotificationAuthorizer(status: .notDetermined, grantsRequest: true)
        let controller = QuotaNotificationSettings(defaults: defaults, authorizer: authorizer)

        await controller.setEnabled(true)

        XCTAssertTrue(controller.isEnabled)
        let count = await authorizer.requestCount
        XCTAssertEqual(count, 1)
    }

    func testDeniedRequestKeepsSwitchOff() async {
        let authorizer = StubNotificationAuthorizer(status: .notDetermined, grantsRequest: false)
        let controller = QuotaNotificationSettings(defaults: defaults, authorizer: authorizer)

        await controller.setEnabled(true)

        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(controller.permissionMessage, "请在系统设置中开启通知")
        let count = await authorizer.requestCount
        XCTAssertEqual(count, 1)
        XCTAssertFalse(defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled))
    }

    func testDisablingTurnsOffAndClearsMessage() async {
        defaults.set(true, forKey: SettingsKeys.quotaAlertsEnabled)
        let controller = QuotaNotificationSettings(
            defaults: defaults,
            authorizer: StubNotificationAuthorizer(status: .authorized)
        )

        await controller.setEnabled(false)

        XCTAssertFalse(controller.isEnabled)
        XCTAssertNil(controller.permissionMessage)
        XCTAssertFalse(defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled))
    }
}
