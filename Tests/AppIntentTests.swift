import SwiftData
import XCTest
@testable import TokenGauge

final class AppIntentTests: XCTestCase {
    // MARK: - 查询

    func testQuerySingleAccountRespectsDisplayMode() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        let service = QuotaIntentService(persistence: fixture.persistence)

        let used = try service.summary(accountID: account.id, displayMode: .used)
        XCTAssertEqual(used.accountName, "工作")
        XCTAssertTrue(used.dialog.contains("工作（Anthropic Claude）"))
        XCTAssertTrue(used.dialog.contains("5 小时窗口：已用"))
        XCTAssertTrue(used.dialog.contains("每周窗口：已用"))
        print("QuotaQueryIntent（已用口径）：\n\(used.dialog)")

        let remaining = try service.summary(accountID: account.id, displayMode: .remaining)
        XCTAssertTrue(remaining.dialog.contains("5 小时窗口：剩余"))
        XCTAssertFalse(remaining.dialog.contains("已用 82"))
        print("QuotaQueryIntent（剩余口径）：\n\(remaining.dialog)")
    }

    func testQueryWithoutAccountPicksMostUrgent() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.seed(.claude, name: "工作")
        fixture.seed(.codex, name: "主力")
        let service = QuotaIntentService(persistence: fixture.persistence)

        let summary = try service.summary(accountID: nil, displayMode: .used)

        XCTAssertTrue(summary.isAggregate)
        XCTAssertEqual(summary.accountCount, 2)
        XCTAssertEqual(summary.accountName, "工作")
        XCTAssertTrue(summary.dialog.hasPrefix("共 2 个账号，最需要关注：工作"))
    }

    func testQueryBalanceAccount() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.openrouter, name: "管理密钥")
        let service = QuotaIntentService(persistence: fixture.persistence)

        let summary = try service.summary(accountID: account.id, displayMode: .used)

        XCTAssertTrue(summary.dialog.contains("余额"))
        XCTAssertTrue(summary.dialog.contains("18.42"))
        XCTAssertTrue(summary.dialog.contains("已用"))
    }

    func testQueryFailsWithoutAccounts() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let service = QuotaIntentService(persistence: fixture.persistence)

        XCTAssertThrowsError(try service.summary(accountID: nil, displayMode: .used)) { error in
            XCTAssertEqual((error as? QuotaIntentError)?.errorDescription, QuotaIntentError.noAccounts.errorDescription)
        }
    }

    func testQueryUnknownAccountFails() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        _ = fixture.seed(.claude, name: "工作")
        let service = QuotaIntentService(persistence: fixture.persistence)

        XCTAssertThrowsError(try service.summary(accountID: UUID(), displayMode: .used)) { error in
            XCTAssertEqual((error as? QuotaIntentError)?.errorDescription, QuotaIntentError.accountNotFound.errorDescription)
        }
    }

    func testEntityCarriesAccountIdentity() {
        let account = Account(provider: .kimi, name: "订阅")
        let entity = QuotaAccountEntity(account: account)

        XCTAssertEqual(entity.id, account.id.uuidString)
        XCTAssertEqual(entity.uuid, account.id)
        XCTAssertEqual(entity.name, "订阅")
        XCTAssertEqual(entity.providerName, "Kimi (Moonshot)")
    }

    // MARK: - 刷新

    func testRefreshAllUsesClientAndPersistsSnapshots() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        fixture.seed(.claude, name: "工作")
        fixture.seed(.codex, name: "主力")

        let service = QuotaIntentService(persistence: fixture.persistence) { account in
            QuotaRefreshEngine.Outcome(
                accountID: account.id,
                fetchedAt: .now,
                result: .success(ProviderFetchResult(usage: Self.fixedUsage(used: 91)))
            )
        }

        let summary = try await service.refresh(accountID: nil, displayMode: .used, writeWidget: false)

        XCTAssertEqual(summary.total, 2)
        XCTAssertEqual(summary.succeeded, 2)
        XCTAssertEqual(summary.failed, 0)
        XCTAssertEqual(summary.dialog, "已刷新 2 个账号，全部成功。")

        let state = fixture.persistence.load()
        XCTAssertEqual(state.snapshots.count, 2)
        XCTAssertTrue(state.snapshots.allSatisfy { $0.usage.windows.first?.usedPercent == 91 })
        XCTAssertTrue(state.snapshots.allSatisfy { $0.issue == nil })
    }

    func testRefreshSingleAccount() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        fixture.seed(.codex, name: "主力")

        let service = QuotaIntentService(persistence: fixture.persistence) { account in
            QuotaRefreshEngine.Outcome(
                accountID: account.id,
                fetchedAt: .now,
                result: .success(ProviderFetchResult(usage: Self.fixedUsage(used: 33)))
            )
        }

        let summary = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)

        XCTAssertEqual(summary.total, 1)
        XCTAssertEqual(summary.succeeded, 1)
        let state = fixture.persistence.load()
        let refreshed = state.snapshots.first { $0.accountID == account.id }
        XCTAssertEqual(refreshed?.usage.windows.first?.usedPercent, 33)
        XCTAssertEqual(state.snapshots.count, 2, "只刷新指定账号，不应新增或丢失快照")
    }

    func testRefreshFailureKeepsPreviousDataAndReportsReason() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        let previous = try XCTUnwrap(
            fixture.persistence.load().snapshots.first?.usage.windows.first?.usedPercent
        )

        let service = QuotaIntentService(persistence: fixture.persistence) { account in
            QuotaRefreshEngine.Outcome(
                accountID: account.id,
                fetchedAt: .now,
                result: .failure(UsageError(.network, "网络不可用或请求超时，请稍后重试"))
            )
        }

        let summary = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)

        XCTAssertEqual(summary.failed, 1)
        XCTAssertTrue(summary.dialog.contains("1 个失败"))
        XCTAssertTrue(summary.dialog.contains("网络不可用"))
        XCTAssertTrue(summary.dialog.contains("工作"))

        let state = fixture.persistence.load()
        let snapshot = try XCTUnwrap(state.snapshots.first)
        XCTAssertEqual(snapshot.usage.windows.first?.usedPercent, previous, "失败时保留上一次成功数据")
        XCTAssertEqual(snapshot.issue?.kind, .network)
    }

    func testRefreshWithoutAccountsFails() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let service = QuotaIntentService(persistence: fixture.persistence)

        do {
            _ = try await service.refresh(accountID: nil, displayMode: .used, writeWidget: false)
            XCTFail("没有账号时应抛出错误")
        } catch {
            XCTAssertEqual((error as? QuotaIntentError)?.errorDescription, QuotaIntentError.noAccounts.errorDescription)
        }
    }

    // MARK: - 刷新写入历史

    @MainActor
    func testRefreshWritesHistorySamples() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        let history = try makeHistoryStore()

        let service = QuotaIntentService(
            persistence: fixture.persistence,
            fetch: { account in
                QuotaRefreshEngine.Outcome(
                    accountID: account.id,
                    fetchedAt: .now,
                    result: .success(ProviderFetchResult(usage: Self.fixedUsage(used: 42)))
                )
            },
            historyStore: { history }
        )

        _ = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)

        let samples = history.samples(
            accountID: account.id,
            windowTitle: "5 小时",
            since: .distantPast
        )
        XCTAssertEqual(samples.count, 1, "Intent 刷新成功后应写入一条历史采样")
        XCTAssertEqual(samples.first?.usedPercent, 42)
    }

    @MainActor
    func testRefreshFailureDoesNotWriteHistory() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        let history = try makeHistoryStore()

        let service = QuotaIntentService(
            persistence: fixture.persistence,
            fetch: { account in
                QuotaRefreshEngine.Outcome(
                    accountID: account.id,
                    fetchedAt: .now,
                    result: .failure(UsageError(.network, "网络不可用"))
                )
            },
            historyStore: { history }
        )

        _ = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)

        XCTAssertTrue(
            history.windowTitles(accountID: account.id).isEmpty,
            "刷新失败时不应写入历史采样"
        )
    }

    @MainActor
    func testRefreshDeduplicatesHistoryWithinSameMinute() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let account = fixture.seed(.claude, name: "工作")
        let history = try makeHistoryStore()
        let minuteStart = try XCTUnwrap(
            Calendar.current.dateInterval(of: .minute, for: .now)?.start
        )
        let capturedAt = minuteStart.addingTimeInterval(1)

        let service = QuotaIntentService(
            persistence: fixture.persistence,
            fetch: { account in
                QuotaRefreshEngine.Outcome(
                    accountID: account.id,
                    fetchedAt: capturedAt,
                    result: .success(ProviderFetchResult(usage: Self.fixedUsage(used: 50)))
                )
            },
            historyStore: { history }
        )

        _ = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)
        _ = try await service.refresh(accountID: account.id, displayMode: .used, writeWidget: false)

        let samples = history.samples(
            accountID: account.id,
            windowTitle: "5 小时",
            since: .distantPast
        )
        XCTAssertEqual(samples.count, 1, "同一分钟内的重复刷新只保留一条采样")
    }

    @MainActor
    private func makeHistoryStore() throws -> HistoryStore {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: QuotaSample.self, configurations: configuration)
        return HistoryStore(container: container)
    }

    // MARK: - 辅助

    private static func fixedUsage(used: Double) -> ProviderUsage {
        ProviderUsage(
            windows: [QuotaWindow(id: "mock-session", kind: .session, usedPercent: used)],
            plan: "Mock"
        )
    }

    /// 测试用固定额度：Claude 最紧迫、Codex 次之，OpenRouter 展示余额。
    private static func fixtureUsage(for provider: ProviderID) -> ProviderUsage {
        switch provider {
        case .claude:
            ProviderUsage(
                windows: [
                    QuotaWindow(id: "claude-session", kind: .session, title: String(localized: "5 小时窗口"), usedPercent: 82),
                    QuotaWindow(id: "claude-weekly", kind: .weekly, title: String(localized: "每周窗口"), usedPercent: 64)
                ],
                plan: "Max"
            )
        case .codex:
            ProviderUsage(
                windows: [
                    QuotaWindow(id: "codex-session", kind: .session, title: String(localized: "5 小时窗口"), usedPercent: 37),
                    QuotaWindow(id: "codex-weekly", kind: .weekly, title: String(localized: "每周窗口"), usedPercent: 71)
                ],
                plan: "Pro"
            )
        case .openrouter:
            ProviderUsage(
                windows: [],
                balance: Balance(
                    amount: Decimal(string: "18.42")!,
                    currency: "USD",
                    paid: nil,
                    granted: nil,
                    used: Decimal(string: "6.58"),
                    total: Decimal(string: "25.00"),
                    monthlyUsed: nil,
                    todayUsed: nil
                )
            )
        default:
            ProviderUsage()
        }
    }

    private final class Fixture {
        let directory: URL
        let persistence: Persistence

        init() throws {
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("TokenGaugeIntentTests-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            persistence = Persistence(fileURL: directory.appendingPathComponent("state.json"))
        }

        /// 写入一个账号及其初始快照，返回账号。
        @discardableResult
        func seed(_ provider: ProviderID, name: String) -> Account {
            let account = Account(provider: provider, name: name)
            var state = persistence.load()
            state.accounts.append(account)
            state.snapshots.append(
                UsageSnapshot(
                    accountID: account.id,
                    fetchedAt: .now,
                    usage: AppIntentTests.fixtureUsage(for: provider),
                    issue: nil
                )
            )
            persistence.save(state)
            return account
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
