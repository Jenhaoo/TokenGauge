import XCTest
@testable import TokenGauge

@MainActor
final class CollapseStateStoreTests: XCTestCase {
    private let suiteName = "CollapseStateStoreTests"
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

    func testDefaultsExpandProvidersAndCollapseAccounts() {
        let store = CollapseStateStore(defaults: defaults)

        XCTAssertTrue(store.isExpanded(.provider(.claude)))
        XCTAssertTrue(store.isExpanded(.provider(.gemini)))
        XCTAssertFalse(store.isExpanded(.account(UUID())))
    }

    func testValuesPersistAcrossStoreInstances() {
        let accountID = UUID()
        let first = CollapseStateStore(defaults: defaults)
        first.setExpanded(false, for: .provider(.claude))
        first.setExpanded(true, for: .account(accountID))

        let second = CollapseStateStore(defaults: defaults)
        XCTAssertFalse(second.isExpanded(.provider(.claude)))
        XCTAssertTrue(second.isExpanded(.account(accountID)))
        // 没写过的分组继续使用默认值。
        XCTAssertTrue(second.isExpanded(.provider(.codex)))
        XCTAssertFalse(second.isExpanded(.account(UUID())))
    }

    func testToggleAndExpandCollapseAll() {
        let accountID = UUID()
        let store = CollapseStateStore(defaults: defaults)

        store.toggle(.provider(.claude))
        XCTAssertFalse(store.isExpanded(.provider(.claude)))
        store.toggle(.account(accountID))
        XCTAssertTrue(store.isExpanded(.account(accountID)))

        let providers: [ProviderID] = [.claude, .gemini]
        let accounts = [accountID]
        store.setAll(expanded: true, providers: providers, accounts: accounts)
        XCTAssertTrue(store.areAllExpanded(providers: providers, accounts: accounts))
        XCTAssertTrue(store.isExpanded(.provider(.claude)))
        XCTAssertTrue(store.isExpanded(.account(accountID)))

        store.setAll(expanded: false, providers: providers, accounts: accounts)
        XCTAssertFalse(store.areAllExpanded(providers: providers, accounts: accounts))
        XCTAssertFalse(store.isExpanded(.provider(.gemini)))
        XCTAssertFalse(store.isExpanded(.account(accountID)))
    }

    func testBrowsingForcesExpansionWithoutChangingSavedState() {
        let accountID = UUID()
        let store = CollapseStateStore(defaults: defaults)
        store.setExpanded(false, for: .provider(.claude))
        store.setExpanded(false, for: .account(accountID))

        XCTAssertTrue(store.isExpanded(.provider(.claude), browsing: true))
        XCTAssertTrue(store.isExpanded(.account(accountID), browsing: true))

        XCTAssertFalse(store.isExpanded(.provider(.claude)))
        XCTAssertFalse(store.isExpanded(.account(accountID)))
    }

    func testResetClearsPersistedState() {
        let accountID = UUID()
        let store = CollapseStateStore(defaults: defaults)
        store.setExpanded(false, for: .provider(.claude))
        store.setExpanded(true, for: .account(accountID))

        CollapseStateStore.reset(defaults: defaults)

        let refreshed = CollapseStateStore(defaults: defaults)
        XCTAssertTrue(refreshed.isExpanded(.provider(.claude)))
        XCTAssertFalse(refreshed.isExpanded(.account(accountID)))
    }
}
