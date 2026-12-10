import XCTest
@testable import TokenGauge

final class QuotaLiveActivityPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let account = Account(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, provider: .claude, name: "工作")
    private let policy = QuotaLiveActivityPolicy()

    func testBelowThresholdDoesNotStart() {
        let actions = actions(usedPercent: 79.9, resetIn: 3600)

        XCTAssertTrue(actions.isEmpty)
    }

    func testThresholdBoundaryStartsOnce() {
        let result = actions(usedPercent: 80, resetIn: 3600)

        guard case .start(let candidate) = result.first else {
            return XCTFail("应启动实时活动，实际为 \(result)")
        }
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(candidate.accountName, "工作")
        XCTAssertEqual(candidate.windowTitle, "5 小时窗口")
        XCTAssertEqual(candidate.remainingPercent, 20)
    }

    func testSameWindowCycleUpdatesInsteadOfStartingAgain() {
        let resetAt = now.addingTimeInterval(3600)
        let key = activeKey(resetAt: resetAt)

        let actions = self.actions(
            usedPercent: 86,
            resetAt: resetAt,
            active: [.init(cycleKey: key, accountID: account.id)]
        )

        XCTAssertEqual(actions.count, 1)
        guard case .update(let candidate) = actions.first else {
            return XCTFail("同一周期应更新，实际为 \(actions)")
        }
        XCTAssertEqual(candidate.usedPercent, 86)
    }

    func testDifferentResetCycleEndsOldAndStartsNew() {
        let oldReset = now.addingTimeInterval(3600)
        let newReset = now.addingTimeInterval(6 * 3600)
        let oldKey = activeKey(resetAt: oldReset)
        let newKey = activeKey(resetAt: newReset)

        let actions = self.actions(
            usedPercent: 86,
            resetAt: newReset,
            active: [.init(cycleKey: oldKey, accountID: account.id)]
        )

        XCTAssertTrue(actions.contains(.start(candidate(usedPercent: 86, resetAt: newReset))))
        XCTAssertTrue(actions.contains(.end(cycleKey: oldKey)))
        XCTAssertFalse(actions.contains(.end(cycleKey: newKey)))
    }

    func testResetEndsActivityAndDoesNotStartAgain() {
        let resetAt = now.addingTimeInterval(-60)
        let key = activeKey(resetAt: resetAt)

        let actions = self.actions(
            usedPercent: 86,
            resetAt: resetAt,
            active: [.init(cycleKey: key, accountID: account.id)]
        )

        XCTAssertEqual(actions, [.end(cycleKey: key)])
    }

    func testDroppingBelowThresholdEndsActivity() {
        let resetAt = now.addingTimeInterval(3600)
        let key = activeKey(resetAt: resetAt)

        let actions = self.actions(
            usedPercent: 40,
            resetAt: resetAt,
            active: [.init(cycleKey: key, accountID: account.id)]
        )

        XCTAssertEqual(actions, [.end(cycleKey: key)])
    }

    func testDisabledSettingEndsAllActivitiesAndStartsNothing() {
        let resetAt = now.addingTimeInterval(3600)
        let key = activeKey(resetAt: resetAt)

        let actions = self.actions(
            usedPercent: 96,
            resetAt: resetAt,
            isEnabled: false,
            active: [.init(cycleKey: key, accountID: account.id)]
        )

        XCTAssertEqual(actions, [.end(cycleKey: key)])
    }

    func testFailedRefreshKeepsExistingActivity() {
        let resetAt = now.addingTimeInterval(3600)
        let key = activeKey(resetAt: resetAt)
        let failed = UsageSnapshot(
            accountID: account.id,
            fetchedAt: now,
            usage: ProviderUsage(),
            issue: UsageIssue(kind: .network, message: "网络错误", occurredAt: now)
        )

        let actions = policy.actions(
            for: input(snapshot: failed),
            active: [.init(cycleKey: key, accountID: account.id)]
        )

        XCTAssertTrue(actions.isEmpty)
    }

    func testNoSnapshotStartsNothing() {
        let input = QuotaLiveActivityPolicy.Input(
            accounts: [account],
            snapshots: [:],
            displayMode: .used,
            threshold: 80,
            isEnabled: true,
            now: now
        )

        XCTAssertTrue(policy.actions(for: input, active: []).isEmpty)
    }

    // MARK: - Helpers

    private func actions(
        usedPercent: Double,
        resetIn: TimeInterval,
        isEnabled: Bool = true,
        active: [QuotaLiveActivityPolicy.ActiveActivity] = []
    ) -> [QuotaLiveActivityPolicy.Action] {
        actions(
            usedPercent: usedPercent,
            resetAt: now.addingTimeInterval(resetIn),
            isEnabled: isEnabled,
            active: active
        )
    }

    private func actions(
        usedPercent: Double,
        resetAt: Date,
        isEnabled: Bool = true,
        active: [QuotaLiveActivityPolicy.ActiveActivity] = []
    ) -> [QuotaLiveActivityPolicy.Action] {
        policy.actions(
            for: input(usedPercent: usedPercent, resetAt: resetAt, isEnabled: isEnabled),
            active: active
        )
    }

    private func input(
        usedPercent: Double = 86,
        resetAt: Date? = nil,
        isEnabled: Bool = true
    ) -> QuotaLiveActivityPolicy.Input {
        let window = QuotaWindow(
            id: "session",
            kind: .session,
            title: "5 小时窗口",
            usedPercent: usedPercent,
            resetAt: resetAt
        )
        let snapshot = UsageSnapshot(
            accountID: account.id,
            fetchedAt: now,
            usage: ProviderUsage(windows: [window]),
            issue: nil
        )
        return input(snapshot: snapshot, isEnabled: isEnabled)
    }

    private func input(
        snapshot: UsageSnapshot,
        isEnabled: Bool = true
    ) -> QuotaLiveActivityPolicy.Input {
        QuotaLiveActivityPolicy.Input(
            accounts: [account],
            snapshots: [account.id: snapshot],
            displayMode: .used,
            threshold: 80,
            isEnabled: isEnabled,
            now: now
        )
    }

    private func activeKey(resetAt: Date) -> String {
        QuotaLiveActivityAttributes.cycleKey(
            accountID: account.id,
            windowID: "session",
            resetAt: resetAt
        )
    }

    private func candidate(usedPercent: Double, resetAt: Date) -> QuotaLiveActivityPolicy.Candidate {
        QuotaLiveActivityPolicy.Candidate(
            accountID: account.id,
            accountName: account.name,
            provider: account.provider,
            windowID: "session",
            windowTitle: "5 小时窗口",
            resetAt: resetAt,
            usedPercent: usedPercent,
            refreshedAt: now,
            displayMode: .used
        )
    }
}
