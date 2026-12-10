import XCTest
import Security
@testable import TokenGauge

@MainActor
final class ICloudSyncControllerTests: XCTestCase {
    private let suiteName = "ICloudSyncControllerTests"
    private var defaults: UserDefaults!
    private var keychain: FakeKeychain!

    override func setUpWithError() throws {
        try super.setUpWithError()
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        keychain = FakeKeychain()
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        keychain = nil
        try super.tearDownWithError()
    }

    // MARK: - 开关与迁移

    func testEnableMigratesEveryCredentialToSynchronizedAttributes() throws {
        let accounts = [makeAccount(name: "A"), makeAccount(name: "B")]
        for account in accounts {
            keychain.credentials[account.id] = [.localOnly: makeCredential(account)]
        }
        let controller = makeController()

        try controller.setEnabled(true, accounts: accounts)

        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(controller.profile, .synchronized)
        XCTAssertEqual(defaults.bool(forKey: SettingsKeys.iCloudSyncEnabled), true)
        for account in accounts {
            XCTAssertEqual(keychain.profiles(for: account.id), [.synchronized])
        }
    }

    func testDisableMigratesBackToLocalAndRemovesIndex() throws {
        defaults.set(true, forKey: SettingsKeys.iCloudSyncEnabled)
        let accounts = [makeAccount(name: "A"), makeAccount(name: "B")]
        for account in accounts {
            keychain.credentials[account.id] = [.synchronized: makeCredential(account)]
        }
        keychain.index = AccountIndex(accounts: accounts)
        keychain.indexProfile = .synchronized
        let controller = makeController()
        XCTAssertTrue(controller.isEnabled)

        try controller.setEnabled(false, accounts: accounts)

        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(controller.profile, .localOnly)
        XCTAssertEqual(defaults.bool(forKey: SettingsKeys.iCloudSyncEnabled), false)
        for account in accounts {
            XCTAssertEqual(keychain.profiles(for: account.id), [.localOnly])
        }
        XCTAssertNil(keychain.index)
    }

    func testAccountsWithoutCredentialAreSkippedDuringMigration() throws {
        let withCredential = makeAccount(name: "有凭证")
        let pending = makeAccount(name: "等待凭证")
        keychain.credentials[withCredential.id] = [.localOnly: makeCredential(withCredential)]
        let controller = makeController()

        try controller.setEnabled(true, accounts: [withCredential, pending])

        XCTAssertEqual(keychain.profiles(for: withCredential.id), [.synchronized])
        XCTAssertTrue(keychain.profiles(for: pending.id).isEmpty)
        XCTAssertEqual(controller.accountsMissingCredential(in: [withCredential, pending]), [pending.id])
    }

    // MARK: - 失败与回滚

    func testWriteFailureKeepsOldItemAndDoesNotEnable() throws {
        let account = makeAccount(name: "A")
        keychain.credentials[account.id] = [.localOnly: makeCredential(account)]
        keychain.failingWrites = [account.id]
        let controller = makeController()

        XCTAssertThrowsError(try controller.setEnabled(true, accounts: [account])) { error in
            guard case ICloudSyncError.migrationFailed = error else {
                return XCTFail("应报告迁移失败，实际为 \(error)")
            }
        }

        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(keychain.profiles(for: account.id), [.localOnly])
        XCTAssertEqual(defaults.bool(forKey: SettingsKeys.iCloudSyncEnabled), false)
    }

    func testDeleteFailureKeepsOldItemAndRollsBackNewItem() throws {
        let account = makeAccount(name: "A")
        keychain.credentials[account.id] = [.localOnly: makeCredential(account)]
        keychain.failingDeleteProfiles = [account.id: [.localOnly]]
        let controller = makeController()

        XCTAssertThrowsError(try controller.setEnabled(true, accounts: [account]))

        XCTAssertEqual(keychain.profiles(for: account.id), [.localOnly], "旧条目必须保留")
        XCTAssertFalse(controller.isEnabled)
    }

    func testPartialFailureRollsBackAlreadyMigratedAccounts() throws {
        let first = makeAccount(name: "A")
        let second = makeAccount(name: "B")
        keychain.credentials[first.id] = [.localOnly: makeCredential(first)]
        keychain.credentials[second.id] = [.localOnly: makeCredential(second)]
        keychain.failingWrites = [second.id]
        let controller = makeController()

        XCTAssertThrowsError(try controller.setEnabled(true, accounts: [first, second]))

        XCTAssertEqual(keychain.profiles(for: first.id), [.localOnly], "已迁移的账号应回滚")
        XCTAssertEqual(keychain.profiles(for: second.id), [.localOnly])
        XCTAssertFalse(controller.isEnabled)
    }

    func testUnavailableKeychainRefusesToEnable() throws {
        keychain.available = false
        let controller = makeController()

        XCTAssertFalse(controller.isEnabled)
        XCTAssertEqual(controller.availability, .unavailable)
        XCTAssertThrowsError(try controller.setEnabled(true, accounts: [])) { error in
            XCTAssertEqual(error as? ICloudSyncError, .unavailable)
        }
        XCTAssertFalse(controller.isEnabled)
    }

    // MARK: - 索引与读取

    func testIndexRoundTripsWithSynchronizedProfile() throws {
        let account = makeAccount(name: "A")
        keychain.credentials[account.id] = [.localOnly: makeCredential(account)]
        let controller = makeController()

        try controller.setEnabled(true, accounts: [account])

        let index = try XCTUnwrap(controller.readIndex())
        XCTAssertEqual(index.accounts, [account])
        XCTAssertEqual(index.schemaVersion, AccountIndex.currentSchemaVersion)
        XCTAssertEqual(keychain.indexProfile, .synchronized)

        try controller.setEnabled(false, accounts: [account])
        XCTAssertNil(try controller.readIndex())
    }

    func testReadQueryIncludesSynchronizableAny() {
        let query = KeychainStore.readQuery(account: "any-account")
        XCTAssertEqual(
            query[kSecAttrSynchronizable as String] as? String,
            kSecAttrSynchronizableAny as String
        )
    }

    func testProfileAttributesMatchSyncRequirements() {
        let sync = KeychainStore.writeAttributes(profile: .synchronized)
        XCTAssertEqual(sync[kSecAttrAccessible as String] as? String, kSecAttrAccessibleAfterFirstUnlock as String)
        XCTAssertEqual(sync[kSecAttrSynchronizable as String] as? Bool, true)

        let local = KeychainStore.writeAttributes(profile: .localOnly)
        XCTAssertEqual(
            local[kSecAttrAccessible as String] as? String,
            kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String
        )
        XCTAssertEqual(local[kSecAttrSynchronizable as String] as? Bool, false)
    }

    func testMissingCredentialStateRequiresSyncEnabled() throws {
        let account = makeAccount(name: "A")
        let controller = makeController()

        XCTAssertTrue(controller.accountsMissingCredential(in: [account]).isEmpty)

        try controller.setEnabled(true, accounts: [account])
        XCTAssertEqual(controller.accountsMissingCredential(in: [account]), [account.id])
    }

    // MARK: - 工具

    private func makeController() -> ICloudSyncController {
        ICloudSyncController(defaults: defaults, keychain: keychain)
    }

    private func makeAccount(name: String) -> Account {
        Account(provider: .claude, name: name)
    }

    private func makeCredential(_ account: Account) -> CredentialRecord {
        CredentialRecord(kind: .apiKey, apiKey: "sk-\(account.id.uuidString.prefix(4))")
    }
}

private enum FakeKeychainError: Error {
    case denied
}

/// 内存 Keychain：按 (账号, 属性组合) 保存条目，读取模拟 Any 语义。
private final class FakeKeychain: KeychainStoring {
    var available = true
    var credentials: [UUID: [KeychainProfile: CredentialRecord]] = [:]
    var index: AccountIndex?
    var indexProfile: KeychainProfile?
    var failingWrites: Set<UUID> = []
    var failingDeletes: Set<UUID> = []
    var failingDeleteProfiles: [UUID: Set<KeychainProfile>] = [:]
    private(set) var readCount = 0

    func isSynchronizableAvailable() -> Bool { available }

    func readCredential(for accountID: UUID) throws -> CredentialRecord? {
        readCount += 1
        guard let items = credentials[accountID] else { return nil }
        return items[.synchronized] ?? items[.localOnly]
    }

    func writeCredential(_ credential: CredentialRecord, for accountID: UUID, profile: KeychainProfile) throws {
        if failingWrites.contains(accountID) { throw FakeKeychainError.denied }
        credentials[accountID, default: [:]][profile] = credential
    }

    func deleteCredential(for accountID: UUID, profile: KeychainProfile?) throws {
        if failingDeletes.contains(accountID) { throw FakeKeychainError.denied }
        if let profile, failingDeleteProfiles[accountID]?.contains(profile) == true {
            throw FakeKeychainError.denied
        }
        if let profile {
            credentials[accountID]?[profile] = nil
        } else {
            credentials[accountID] = nil
        }
    }

    func readIndex() throws -> AccountIndex? { index }

    func writeIndex(_ index: AccountIndex, profile: KeychainProfile) throws {
        self.index = index
        indexProfile = profile
    }

    func deleteIndex() throws {
        index = nil
        indexProfile = nil
    }

    func profiles(for accountID: UUID) -> Set<KeychainProfile> {
        Set(credentials[accountID]?.keys.map { $0 } ?? [])
    }
}
