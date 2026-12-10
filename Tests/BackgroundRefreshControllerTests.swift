import XCTest
@testable import TokenGauge

final class BackgroundRefreshControllerTests: XCTestCase {
    private let suiteName = "BackgroundRefreshControllerTests"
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

    @MainActor
    func testDefaultsEnableRefreshEveryHour() {
        XCTAssertTrue(BackgroundRefreshController.isEnabled(in: defaults))
        XCTAssertEqual(BackgroundRefreshController.intervalMinutes(in: defaults), 60)
        XCTAssertEqual(BackgroundRefreshController.defaultInterval, 60)
    }

    @MainActor
    func testAllowedIntervalsMapToEarliestBeginDate() {
        XCTAssertEqual(BackgroundRefreshController.allowedIntervals, [30, 60, 120, 240])
        let expected: [Int: TimeInterval] = [30: 1800, 60: 3600, 120: 7200, 240: 14400]

        for minutes in BackgroundRefreshController.allowedIntervals {
            defaults.set(minutes, forKey: SettingsKeys.backgroundRefreshInterval)

            XCTAssertEqual(BackgroundRefreshController.intervalMinutes(in: defaults), minutes)
            XCTAssertEqual(
                BackgroundRefreshController.earliestInterval(forMinutes: minutes),
                expected[minutes]
            )
        }
    }

    @MainActor
    func testInvalidIntervalFallsBackToDefault() {
        defaults.set(45, forKey: SettingsKeys.backgroundRefreshInterval)

        XCTAssertEqual(BackgroundRefreshController.intervalMinutes(in: defaults), 60)
    }

    @MainActor
    func testDisabledSettingIsPersisted() {
        defaults.set(false, forKey: SettingsKeys.backgroundRefreshEnabled)

        XCTAssertFalse(BackgroundRefreshController.isEnabled(in: defaults))
    }
}
