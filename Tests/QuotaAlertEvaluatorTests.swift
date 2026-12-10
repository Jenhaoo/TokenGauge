import XCTest
@testable import TokenGauge

final class QuotaAlertEvaluatorTests: XCTestCase {
    private let suiteName = "QuotaAlertEvaluatorTests"
    private var defaults: UserDefaults!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(true, forKey: SettingsKeys.quotaAlertsEnabled)
        defaults.set(80, forKey: SettingsKeys.quotaAlertThreshold)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try super.tearDownWithError()
    }

    func testDisabledSwitchPostsNothing() {
        defaults.set(false, forKey: SettingsKeys.quotaAlertsEnabled)

        XCTAssertTrue(pending(usedPercent: 96, resetIn: 3600).isEmpty)

        defaults.set(true, forKey: SettingsKeys.quotaAlertsEnabled)
        XCTAssertEqual(pending(usedPercent: 96, resetIn: 3600).count, 1)
    }

    func testThresholdBoundaryIsInclusive() {
        XCTAssertTrue(pending(usedPercent: 79.9, resetIn: 3600).isEmpty)

        let alerts = pending(usedPercent: 80, resetIn: 3600)

        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.kind, .threshold)
        XCTAssertEqual(alerts.first?.title, "工作 · 5 小时窗口")
    }

    func testSameWindowCycleFiresOnceAndNewResetFiresAgain() {
        let firstReset = now.addingTimeInterval(2 * 3600 + 13 * 60)
        let first = pending(usedPercent: 84, resetAt: firstReset)
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first.first?.body(now: now), "已用 84%，2 小时 13 分后重置")

        let repeated = pending(usedPercent: 84, resetAt: firstReset)
        XCTAssertTrue(repeated.isEmpty)

        let nextCycle = pending(usedPercent: 84, resetAt: firstReset.addingTimeInterval(5 * 3600))
        XCTAssertEqual(nextCycle.count, 1)
    }

    func testOverLimitFiresOncePerCycle() {
        let resetAt = now.addingTimeInterval(3600)
        let alerts = pending(usedPercent: 120, resetAt: resetAt)

        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.kind, .overLimit)
        XCTAssertEqual(alerts.first?.body(now: now), "已超额，1 小时后重置")

        XCTAssertTrue(pending(usedPercent: 120, resetAt: resetAt).isEmpty)
        defaults.set(70, forKey: SettingsKeys.quotaAlertThreshold)
        XCTAssertTrue(pending(usedPercent: 120, resetAt: resetAt).isEmpty)
    }

    func testOverLimitAfterThresholdAlertFiresSeparatelyOnce() {
        let resetAt = now.addingTimeInterval(3600)
        XCTAssertEqual(pending(usedPercent: 84, resetAt: resetAt).count, 1)
        XCTAssertEqual(pending(usedPercent: 120, resetAt: resetAt).first?.kind, .overLimit)
        XCTAssertTrue(pending(usedPercent: 120, resetAt: resetAt).isEmpty)
    }

    func testThresholdChangeStartsANewAlertForTheSameCycle() {
        let resetAt = now.addingTimeInterval(3600)
        XCTAssertEqual(pending(usedPercent: 82, resetAt: resetAt).count, 1)
        XCTAssertTrue(pending(usedPercent: 82, resetAt: resetAt).isEmpty)

        defaults.set(70, forKey: SettingsKeys.quotaAlertThreshold)
        XCTAssertEqual(pending(usedPercent: 82, resetAt: resetAt).count, 1)
    }

    func testNoNotificationWithoutUsableData() {
        let account = account

        XCTAssertTrue(
            QuotaAlertEvaluator(defaults: defaults)
                .pendingAlerts(accounts: [account], snapshots: [:], now: now)
                .isEmpty
        )

        let failed = UsageSnapshot(
            accountID: account.id,
            fetchedAt: now,
            usage: ProviderUsage(windows: [window(usedPercent: 96, resetAt: now.addingTimeInterval(3600))]),
            issue: UsageIssue(kind: .network, message: "网络错误", occurredAt: now)
        )
        XCTAssertTrue(
            QuotaAlertEvaluator(defaults: defaults)
                .pendingAlerts(accounts: [account], snapshots: [account.id: failed], now: now)
                .isEmpty
        )

        let empty = UsageSnapshot(accountID: account.id, fetchedAt: now, usage: ProviderUsage(), issue: nil)
        XCTAssertTrue(
            QuotaAlertEvaluator(defaults: defaults)
                .pendingAlerts(accounts: [account], snapshots: [account.id: empty], now: now)
                .isEmpty
        )
    }

    func testResetClearsSettingsAndDedupState() {
        XCTAssertEqual(pending(usedPercent: 84, resetIn: 3600).count, 1)

        QuotaAlertEvaluator.reset(defaults: defaults)

        XCTAssertFalse(defaults.bool(forKey: SettingsKeys.quotaAlertsEnabled))
    }

    private let account = Account(provider: .claude, name: "工作")

    // MARK: - Helpers

    private func window(usedPercent: Double, resetAt: Date?) -> QuotaWindow {
        QuotaWindow(
            id: "session",
            kind: .session,
            title: "5 小时窗口",
            usedPercent: usedPercent,
            resetAt: resetAt
        )
    }

    private func snapshots(usedPercent: Double, resetIn: TimeInterval) -> [UUID: UsageSnapshot] {
        snapshots(usedPercent: usedPercent, resetAt: now.addingTimeInterval(resetIn))
    }

    private func snapshots(usedPercent: Double, resetAt: Date) -> [UUID: UsageSnapshot] {
        [
            account.id: UsageSnapshot(
                accountID: account.id,
                fetchedAt: now,
                usage: ProviderUsage(windows: [window(usedPercent: usedPercent, resetAt: resetAt)]),
                issue: nil
            )
        ]
    }

    private func pending(usedPercent: Double, resetIn: TimeInterval) -> [QuotaAlert] {
        pending(usedPercent: usedPercent, resetAt: now.addingTimeInterval(resetIn))
    }

    private func pending(usedPercent: Double, resetAt: Date) -> [QuotaAlert] {
        QuotaAlertEvaluator(defaults: defaults).pendingAlerts(
            accounts: [account],
            snapshots: snapshots(usedPercent: usedPercent, resetAt: resetAt),
            now: now
        )
    }
}
