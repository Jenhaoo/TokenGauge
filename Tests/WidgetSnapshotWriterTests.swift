import XCTest
@testable import TokenGauge

final class WidgetSnapshotWriterTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testMakeIncludesDisplayFieldsAndSkipsEmptyAccounts() {
        let account = Account(provider: .claude, name: "工作")
        let usage = ProviderUsage(
            windows: [
                QuotaWindow(
                    id: "session",
                    kind: .session,
                    title: "5 小时窗口",
                    usedPercent: 82,
                    resetAt: now.addingTimeInterval(2 * 3600)
                )
            ]
        )
        let snapshot = UsageSnapshot(accountID: account.id, fetchedAt: now, usage: usage, issue: nil)

        let balanceAccount = Account(provider: .deepseek, name: "余额")
        let balanceUsage = ProviderUsage(
            balance: Balance(
                amount: Decimal(string: "42.60")!,
                currency: "CNY",
                paid: nil,
                granted: nil,
                used: nil,
                total: nil,
                monthlyUsed: nil,
                todayUsed: nil
            )
        )
        let balanceSnapshot = UsageSnapshot(accountID: balanceAccount.id, fetchedAt: now, usage: balanceUsage, issue: nil)

        let emptyAccount = Account(provider: .gemini, name: "空数据")
        let emptySnapshot = UsageSnapshot(accountID: emptyAccount.id, fetchedAt: now, usage: ProviderUsage(), issue: nil)

        let neverRefreshed = Account(provider: .codex, name: "未刷新")

        let result = WidgetSnapshot.make(
            accounts: [account, balanceAccount, emptyAccount, neverRefreshed],
            snapshots: [
                account.id: snapshot,
                balanceAccount.id: balanceSnapshot,
                emptyAccount.id: emptySnapshot
            ],
            displayMode: .remaining,
            now: now
        )

        XCTAssertEqual(result.updatedAt, now)
        XCTAssertEqual(result.effectiveDisplayMode, .remaining)
        XCTAssertEqual(result.accounts.count, 2)

        let first = result.accounts.first { $0.id == account.id }
        XCTAssertEqual(first?.name, "工作")
        XCTAssertEqual(first?.provider, .claude)
        XCTAssertEqual(first?.windows.first?.title, "5 小时窗口")
        XCTAssertEqual(first?.windows.first?.usedPercent, 82)
        XCTAssertEqual(first?.windows.first?.resetAt, now.addingTimeInterval(2 * 3600))
        XCTAssertNil(first?.balance)
        XCTAssertEqual(first?.updatedAt, now)

        let balance = result.accounts.first { $0.id == balanceAccount.id }
        XCTAssertEqual(balance?.provider, .deepseek)
        XCTAssertEqual(balance?.balance?.amount, Decimal(string: "42.60"))
        XCTAssertEqual(balance?.balance?.currency, "CNY")
        XCTAssertTrue(balance?.windows.isEmpty ?? false)
    }
}
