import XCTest
@testable import TokenGauge

final class WidgetSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - 编解码

    func testSnapshotRoundTripsThroughJSON() throws {
        let snapshot = makeSnapshot()
        let data = try WidgetSnapshotStore.encode(snapshot)
        let decoded = try WidgetSnapshotStore.decode(data)

        XCTAssertEqual(decoded.schemaVersion, snapshot.schemaVersion)
        XCTAssertEqual(decoded.updatedAt.timeIntervalSince1970, snapshot.updatedAt.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(decoded.accounts, snapshot.accounts)
    }

    func testStoreSaveAndLoad() throws {
        let suiteName = "WidgetSnapshotStoreTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let snapshot = makeSnapshot()
        WidgetSnapshotStore.save(snapshot, to: defaults)

        let loaded = try XCTUnwrap(WidgetSnapshotStore.load(from: defaults))
        XCTAssertEqual(loaded.accounts.count, snapshot.accounts.count)
        XCTAssertEqual(loaded.accounts.first?.name, snapshot.accounts.first?.name)
    }

    func testLoadReturnsNilWithoutData() throws {
        let suiteName = "WidgetSnapshotEmptyTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertNil(WidgetSnapshotStore.load(from: defaults))
    }

    // MARK: - 显示口径

    func testSnapshotCarriesDisplayModeThroughJSON() throws {
        let snapshot = makeSnapshot(displayMode: .remaining)

        let decoded = try WidgetSnapshotStore.decode(WidgetSnapshotStore.encode(snapshot))

        XCTAssertEqual(decoded.effectiveDisplayMode, .remaining)
    }

    func testSnapshotWithoutDisplayModeDefaultsToUsed() throws {
        let data = Data("""
        {"schemaVersion":1,"updatedAt":0,"accounts":[]}
        """.utf8)

        let snapshot = try WidgetSnapshotStore.decode(data)

        XCTAssertNil(snapshot.displayMode)
        XCTAssertEqual(snapshot.effectiveDisplayMode, .used)
    }

    func testPrimaryDisplayFollowsMode() {
        let account = makeAccount(name: "工作", percents: [82])

        XCTAssertEqual(account.primaryDisplay(mode: .used), "82%")
        XCTAssertEqual(account.primaryDisplay(mode: .remaining), "剩余 18%")
        XCTAssertEqual(
            account.accessibilityDescription(now: now, mode: .remaining),
            "工作，窗口 82，剩余 18%，1时后重置"
        )
    }

    // MARK: - 过期判断

    func testSnapshotIsStaleOnlyAfterTwoHours() {
        let exactlyTwoHours = makeSnapshot(updatedAt: now.addingTimeInterval(-2 * 3600))
        XCTAssertFalse(exactlyTwoHours.isStale(now: now))

        let overTwoHours = makeSnapshot(updatedAt: now.addingTimeInterval(-2 * 3600 - 1))
        XCTAssertTrue(overTwoHours.isStale(now: now))
    }

    // MARK: - 紧迫度选择

    func testMostUrgentAccountUsesHighestWindowAcrossAccounts() {
        let low = makeAccount(name: "低", percents: [45])
        let high = makeAccount(name: "高", percents: [30, 92])
        let middle = makeAccount(name: "中", percents: [70])
        let snapshot = makeSnapshot(accounts: [low, middle, high])

        XCTAssertEqual(snapshot.mostUrgentAccount?.id, high.id)
        XCTAssertEqual(snapshot.mostUrgentAccount?.worstWindow?.usedPercent, 92)
        XCTAssertEqual(snapshot.rankedAccounts.map(\.name), ["高", "中", "低"])
    }

    func testWorstWindowWithinAccountIsSelected() {
        let account = makeAccount(name: "多窗口", percents: [12, 88, 64])
        let snapshot = makeSnapshot(accounts: [account])

        XCTAssertEqual(snapshot.mostUrgentAccount?.worstWindow?.usedPercent, 88)
        XCTAssertEqual(snapshot.mostUrgentAccount?.worstWindow?.title, "窗口 88")
    }

    func testBalanceOnlyAccountRanksAfterWindowAccounts() {
        let windowAccount = makeAccount(name: "窗口", percents: [10])
        let balanceAccount = makeBalanceAccount(name: "余额", amount: 42.6)
        let snapshot = makeSnapshot(accounts: [balanceAccount, windowAccount])

        XCTAssertEqual(snapshot.mostUrgentAccount?.id, windowAccount.id)
        XCTAssertEqual(snapshot.rankedAccounts.last?.id, balanceAccount.id)

        let onlyBalance = makeSnapshot(accounts: [balanceAccount])
        XCTAssertEqual(onlyBalance.mostUrgentAccount?.id, balanceAccount.id)
        XCTAssertNil(onlyBalance.mostUrgentAccount?.worstWindow)
        XCTAssertEqual(onlyBalance.mostUrgentAccount?.balance?.amount, Decimal(string: "42.6"))
    }

    func testRankedAccountsSupportMediumLimit() {
        let accounts = (1...5).map { makeAccount(name: "账号 \($0)", percents: [Double($0) * 10]) }
        let snapshot = makeSnapshot(accounts: accounts)
        let medium = Array(snapshot.rankedAccounts.prefix(WidgetShared.mediumAccountLimit))

        XCTAssertEqual(medium.count, 3)
        XCTAssertEqual(medium.map(\.name), ["账号 5", "账号 4", "账号 3"])
    }

    // MARK: - 时间线

    func testNextRefreshUsesSoonerOfResetAndThirtyMinutes() {
        let soon = WidgetAccountSnapshot(
            id: UUID(),
            name: "即将重置",
            provider: .claude,
            windows: [
                WidgetQuotaWindow(id: "a", title: "5 小时窗口", usedPercent: 50, resetAt: now.addingTimeInterval(10 * 60)),
                WidgetQuotaWindow(id: "b", title: "每周窗口", usedPercent: 20, resetAt: now.addingTimeInterval(3 * 3600))
            ],
            balance: nil,
            updatedAt: now
        )
        XCTAssertEqual(
            makeSnapshot(accounts: [soon]).nextRefreshDate(now: now),
            now.addingTimeInterval(10 * 60)
        )
    }

    func testNextRefreshFallsBackToThirtyMinutes() {
        let account = WidgetAccountSnapshot(
            id: UUID(),
            name: "无重置时间",
            provider: .codex,
            windows: [WidgetQuotaWindow(id: "a", title: "5 小时窗口", usedPercent: 50)],
            balance: nil,
            updatedAt: now
        )
        XCTAssertEqual(
            makeSnapshot(accounts: [account]).nextRefreshDate(now: now),
            now.addingTimeInterval(WidgetShared.reloadInterval)
        )
    }

    // MARK: - 深链接

    func testAccountDeepLinkRoundTrip() {
        let id = UUID()
        let url = WidgetShared.DeepLink.account(id)

        XCTAssertEqual(url.scheme, "tokengauge")
        XCTAssertEqual(WidgetShared.DeepLink.accountID(from: url), id)
        XCTAssertNil(WidgetShared.DeepLink.accountID(from: WidgetShared.DeepLink.dashboard))
    }

    // MARK: - 辅助

    private func makeSnapshot(
        accounts: [WidgetAccountSnapshot]? = nil,
        updatedAt: Date? = nil,
        displayMode: QuotaDisplayMode? = nil
    ) -> WidgetSnapshot {
        WidgetSnapshot(
            schemaVersion: WidgetSnapshot.currentSchemaVersion,
            updatedAt: updatedAt ?? now,
            accounts: accounts ?? [
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "工作",
                    provider: .claude,
                    windows: [
                        WidgetQuotaWindow(
                            id: "session",
                            title: "5 小时窗口",
                            usedPercent: 82,
                            resetAt: now.addingTimeInterval(2 * 3600)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                )
            ],
            displayMode: displayMode
        )
    }

    private func makeAccount(name: String, percents: [Double]) -> WidgetAccountSnapshot {
        WidgetAccountSnapshot(
            id: UUID(),
            name: name,
            provider: .claude,
            windows: percents.map { percent in
                WidgetQuotaWindow(
                    id: "\(name)-\(percent)",
                    title: "窗口 \(Int(percent))",
                    usedPercent: percent,
                    resetAt: now.addingTimeInterval(3600)
                )
            },
            balance: nil,
            updatedAt: now
        )
    }

    private func makeBalanceAccount(name: String, amount: Decimal) -> WidgetAccountSnapshot {
        WidgetAccountSnapshot(
            id: UUID(),
            name: name,
            provider: .deepseek,
            windows: [],
            balance: WidgetBalanceSnapshot(amount: amount, currency: "CNY"),
            updatedAt: now
        )
    }
}
