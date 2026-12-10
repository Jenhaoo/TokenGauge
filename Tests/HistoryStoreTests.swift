import SwiftData
import XCTest
@testable import TokenGauge

@MainActor
final class HistoryStoreTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStore() throws -> HistoryStore {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: QuotaSample.self, configurations: configuration)
        return HistoryStore(container: container)
    }

    private func makeAccount() -> Account {
        Account(provider: .claude, name: "工作")
    }

    private func makeSnapshot(
        accountID: UUID,
        windows: [(title: String, used: Double)],
        at date: Date
    ) -> UsageSnapshot {
        UsageSnapshot(
            accountID: accountID,
            fetchedAt: date,
            usage: ProviderUsage(
                windows: windows.map { window in
                    QuotaWindow(
                        id: window.title,
                        kind: .session,
                        title: window.title,
                        usedPercent: window.used,
                        resetAt: date.addingTimeInterval(3_600)
                    )
                }
            ),
            issue: nil
        )
    }

    // MARK: - 追加与去重

    func testAppendDeduplicatesWithinSameMinute() throws {
        let store = try makeStore()
        let account = makeAccount()
        let title = "5 小时窗口"

        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 20)], at: base),
            now: base
        )
        // 同一分钟内的第二次刷新不新增。
        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 25)], at: base.addingTimeInterval(30)),
            now: base.addingTimeInterval(30)
        )

        var samples = store.samples(accountID: account.id, windowTitle: title, since: base.addingTimeInterval(-1))
        XCTAssertEqual(samples.count, 1)
        XCTAssertEqual(samples.first?.usedPercent, 20)
        XCTAssertEqual(samples.first?.provider, "claude")

        // 跨到下一分钟则新增一条。
        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 30)], at: base.addingTimeInterval(61)),
            now: base.addingTimeInterval(61)
        )
        samples = store.samples(accountID: account.id, windowTitle: title, since: base.addingTimeInterval(-1))
        XCTAssertEqual(samples.count, 2)
        XCTAssertEqual(samples.map(\.usedPercent), [20, 30])
    }

    func testAppendSkipsWindowsWithoutPercent() throws {
        let store = try makeStore()
        let account = makeAccount()
        let snapshot = UsageSnapshot(
            accountID: account.id,
            fetchedAt: base,
            usage: ProviderUsage(
                windows: [
                    QuotaWindow(id: "empty", kind: .session, title: "无百分比", usedPercent: nil)
                ]
            ),
            issue: nil
        )

        store.append(account: account, snapshot: snapshot, now: base)

        XCTAssertTrue(store.windowTitles(accountID: account.id).isEmpty)
    }

    // MARK: - 保留期

    func testAppendPrunesSamplesOlderThanThirtyDays() throws {
        let store = try makeStore()
        let account = makeAccount()
        let title = "5 小时窗口"
        let old = base.addingTimeInterval(-31 * 86_400)
        let recent = base.addingTimeInterval(-29 * 86_400)

        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 10)], at: old),
            now: base
        )
        XCTAssertTrue(
            store.samples(accountID: account.id, windowTitle: title, since: old.addingTimeInterval(-1)).isEmpty
        )

        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 20)], at: recent),
            now: base
        )
        let samples = store.samples(
            accountID: account.id,
            windowTitle: title,
            since: old.addingTimeInterval(-1)
        )
        XCTAssertEqual(samples.count, 1)
        XCTAssertEqual(samples.first?.usedPercent, 20)
    }

    func testPruneRemovesOnlyExpiredSamples() throws {
        let store = try makeStore()
        let account = makeAccount()
        let title = "5 小时窗口"

        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 20)], at: base),
            now: base
        )
        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 30)], at: base.addingTimeInterval(60)),
            now: base.addingTimeInterval(60)
        )

        // 把参考时间推后 31 天，两条都应被裁剪。
        store.prune(now: base.addingTimeInterval(31 * 86_400))
        XCTAssertTrue(
            store.samples(accountID: account.id, windowTitle: title, since: base.addingTimeInterval(-1)).isEmpty
        )
    }

    // MARK: - 过滤与清理

    func testSamplesFilterByWindow() throws {
        let store = try makeStore()
        let account = makeAccount()

        store.append(
            account: account,
            snapshot: makeSnapshot(
                accountID: account.id,
                windows: [("5 小时窗口", 20), ("每周窗口", 60)],
                at: base
            ),
            now: base
        )

        let session = store.samples(
            accountID: account.id,
            windowTitle: "5 小时窗口",
            since: base.addingTimeInterval(-1)
        )
        let weekly = store.samples(
            accountID: account.id,
            windowTitle: "每周窗口",
            since: base.addingTimeInterval(-1)
        )

        XCTAssertEqual(session.count, 1)
        XCTAssertEqual(session.first?.usedPercent, 20)
        XCTAssertEqual(weekly.count, 1)
        XCTAssertEqual(weekly.first?.usedPercent, 60)
        XCTAssertEqual(Set(store.windowTitles(accountID: account.id)), ["5 小时窗口", "每周窗口"])
    }

    func testSamplesRespectSinceAndSortAscending() throws {
        let store = try makeStore()
        let account = makeAccount()
        let title = "5 小时窗口"

        for step in 0..<4 {
            let date = base.addingTimeInterval(Double(step) * 60)
            store.append(
                account: account,
                snapshot: makeSnapshot(accountID: account.id, windows: [(title, Double(step) * 10)], at: date),
                now: date
            )
        }

        let samples = store.samples(
            accountID: account.id,
            windowTitle: title,
            since: base.addingTimeInterval(60)
        )
        XCTAssertEqual(samples.count, 3)
        XCTAssertEqual(samples.map(\.usedPercent), [10, 20, 30])
        XCTAssertEqual(samples.map(\.capturedAt), samples.map(\.capturedAt).sorted())
    }

    func testDeleteSamplesForAccount() throws {
        let store = try makeStore()
        let account = makeAccount()
        let title = "5 小时窗口"

        store.append(
            account: account,
            snapshot: makeSnapshot(accountID: account.id, windows: [(title, 20)], at: base),
            now: base
        )
        store.deleteSamples(accountID: account.id)

        XCTAssertTrue(store.samples(accountID: account.id, windowTitle: title, since: .distantPast).isEmpty)
    }
}
