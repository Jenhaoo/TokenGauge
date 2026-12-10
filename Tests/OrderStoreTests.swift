import XCTest
@testable import TokenGauge

@MainActor
final class OrderStoreTests: XCTestCase {
    private let suiteName = "OrderStoreTests"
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

    func testDefaultFallbackUsesRegistryProviderOrderAndInputAccountOrder() {
        let store = OrderStore(defaults: defaults)
        let first = account("B", id: UUID())
        let second = account("A", id: UUID())

        XCTAssertEqual(
            store.orderedProviders(from: [.gemini, .claude, .newapi]),
            [.claude, .gemini, .newapi]
        )
        XCTAssertEqual(
            store.orderedAccounts([first, second], provider: .claude).map(\.id),
            [first.id, second.id]
        )
    }

    func testMoveProviderPersistsAndResolves() {
        let store = OrderStore(defaults: defaults)

        XCTAssertTrue(
            store.moveProviders(
                fromOffsets: IndexSet(integer: 0),
                toOffset: 3,
                in: [.claude, .codex, .gemini]
            )
        )

        XCTAssertEqual(store.providerOrder, [.codex, .gemini, .claude])
        XCTAssertEqual(
            store.orderedProviders(from: [.gemini, .claude, .codex]),
            [.codex, .gemini, .claude]
        )
    }

    func testMoveAccountWithinProvider() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", id: UUID())
        let c = account("C", id: UUID())

        XCTAssertTrue(
            store.moveAccounts(
                fromOffsets: IndexSet(integer: 0),
                toOffset: 3,
                in: [a, b, c],
                provider: .claude
            )
        )

        XCTAssertEqual(
            store.orderedAccounts([a, b, c], provider: .claude).map(\.id),
            [b.id, c.id, a.id]
        )
        XCTAssertEqual(store.accountOrder[.claude], [b.id, c.id, a.id])
    }

    func testCrossProviderMoveIsRejected() {
        let store = OrderStore(defaults: defaults)
        let claude = account("Claude", id: UUID())
        let gemini = account("Gemini", provider: .gemini, id: UUID())

        XCTAssertFalse(
            store.moveAccounts(
                fromOffsets: IndexSet(integer: 0),
                toOffset: 2,
                in: [claude, gemini],
                provider: .claude
            )
        )

        XCTAssertNil(store.accountOrder[.claude])
        XCTAssertEqual(
            store.orderedAccounts([claude, gemini], provider: .claude).map(\.id),
            [claude.id]
        )
    }

    func testNewProvidersAndAccountsAppendToEnd() {
        let store = OrderStore(defaults: defaults)
        _ = store.moveProviders(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 2,
            in: [.claude, .gemini]
        )

        let a = account("A", id: UUID())
        let b = account("B", id: UUID())
        _ = store.moveAccounts(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 2,
            in: [a, b],
            provider: .claude
        )

        let c = account("C", id: UUID())
        XCTAssertEqual(
            store.orderedProviders(from: [.claude, .gemini, .codex]),
            [.gemini, .claude, .codex]
        )
        XCTAssertEqual(
            store.orderedAccounts([a, b, c], provider: .claude).map(\.name),
            ["B", "A", "C"]
        )
    }

    func testPruneRemovesDeletedAccounts() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", id: UUID())
        let c = account("C", id: UUID())
        _ = store.moveAccounts(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 3,
            in: [a, b, c],
            provider: .claude
        )

        store.prune(accounts: [a, c])
        XCTAssertEqual(store.accountOrder[.claude], [c.id, a.id])

        store.prune(accounts: [])
        XCTAssertNil(store.accountOrder[.claude])
    }

    func testResetToDefaultClearsSavedOrder() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", id: UUID())
        _ = store.moveProviders(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 2,
            in: [.claude, .gemini]
        )
        _ = store.moveAccounts(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 2,
            in: [a, b],
            provider: .claude
        )

        store.resetToDefault()

        XCTAssertEqual(store.orderedProviders(from: [.gemini, .claude]), [.claude, .gemini])
        XCTAssertEqual(
            store.orderedAccounts([a, b], provider: .claude).map(\.id),
            [a.id, b.id]
        )
        XCTAssertTrue(OrderStore(defaults: defaults).providerOrder.isEmpty)
    }

    func testPersistenceRoundTrip() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", id: UUID())
        let c = account("C", id: UUID())
        _ = store.moveProviders(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 3,
            in: [.claude, .codex, .gemini]
        )
        _ = store.moveAccounts(
            fromOffsets: IndexSet(integer: 0),
            toOffset: 3,
            in: [a, b, c],
            provider: .claude
        )

        let reloaded = OrderStore(defaults: defaults)

        XCTAssertEqual(reloaded.providerOrder, [.codex, .gemini, .claude])
        XCTAssertEqual(reloaded.accountOrder[.claude], [b.id, c.id, a.id])
        XCTAssertEqual(
            reloaded.orderedAccounts([a, b, c], provider: .claude).map(\.id),
            [b.id, c.id, a.id]
        )
    }

    func testInvalidMoveIsRejected() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())

        XCTAssertFalse(
            store.moveProviders(
                fromOffsets: IndexSet(integer: 5),
                toOffset: 0,
                in: [.claude, .gemini]
            )
        )
        XCTAssertFalse(
            store.moveAccounts(
                fromOffsets: IndexSet(),
                toOffset: 0,
                in: [a],
                provider: .claude
            )
        )
        XCTAssertTrue(store.providerOrder.isEmpty)
        XCTAssertTrue(store.accountOrder.isEmpty)
    }

    // MARK: - 编辑模式扁平列表

    func testFlatEditMoveReordersProviderGroups() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", provider: .codex, id: UUID())
        let c = account("C", provider: .gemini, id: UUID())
        let entries: [OrderStore.Entry] = [
            .provider(.claude), .account(a),
            .provider(.codex), .account(b),
            .provider(.gemini), .account(c)
        ]

        // 把 Claude 拖到 Gemini 之前。
        XCTAssertTrue(store.move(in: entries, fromOffsets: IndexSet(integer: 0), toOffset: 4))
        XCTAssertEqual(store.providerOrder, [.codex, .claude, .gemini])
    }

    func testFlatEditMoveKeepsAccountsWithinProvider() {
        let store = OrderStore(defaults: defaults)
        let a1 = account("A1", id: UUID())
        let a2 = account("A2", id: UUID())
        let b = account("B", provider: .codex, id: UUID())
        let entries: [OrderStore.Entry] = [
            .provider(.claude), .account(a1), .account(a2),
            .provider(.codex), .account(b)
        ]

        // 把 A2 拖到 A1 之前。
        XCTAssertTrue(store.move(in: entries, fromOffsets: IndexSet(integer: 2), toOffset: 1))
        XCTAssertEqual(store.accountOrder[.claude], [a2.id, a1.id])
    }

    func testFlatEditMoveAccountToProviderEnd() {
        let store = OrderStore(defaults: defaults)
        let a1 = account("A1", id: UUID())
        let a2 = account("A2", id: UUID())
        let b = account("B", provider: .codex, id: UUID())
        let entries: [OrderStore.Entry] = [
            .provider(.claude), .account(a1), .account(a2),
            .provider(.codex), .account(b)
        ]

        // 把 A1 拖到 Codex 标题之前，即本供应商末尾。
        XCTAssertTrue(store.move(in: entries, fromOffsets: IndexSet(integer: 1), toOffset: 3))
        XCTAssertEqual(store.accountOrder[.claude], [a2.id, a1.id])
    }

    func testFlatEditMoveRejectsCrossProviderAccountDrop() {
        let store = OrderStore(defaults: defaults)
        let a = account("A", id: UUID())
        let b = account("B", provider: .codex, id: UUID())
        let entries: [OrderStore.Entry] = [
            .provider(.claude), .account(a),
            .provider(.codex), .account(b)
        ]

        XCTAssertFalse(store.move(in: entries, fromOffsets: IndexSet(integer: 3), toOffset: 1))
        XCTAssertNil(store.accountOrder[.codex])
        XCTAssertNil(store.accountOrder[.claude])
    }

    private func account(_ name: String, provider: ProviderID = .claude, id: UUID) -> Account {
        Account(id: id, provider: provider, name: name)
    }
}
