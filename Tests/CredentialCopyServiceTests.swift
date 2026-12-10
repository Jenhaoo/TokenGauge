import XCTest
@testable import TokenGauge

@MainActor
final class CredentialCopyServiceTests: XCTestCase {
    private var accountID = UUID()

    override func setUp() async throws {
        accountID = UUID()
    }

    override func tearDown() async throws {
        try? KeychainStore.delete(for: accountID)
    }

    // MARK: - 成功与失败

    func testSuccessfulCopyWritesSecretExactlyOnce() async throws {
        let authenticator = FakeAuthenticator()
        let clipboard = FakeClipboard()
        let service = makeService(authenticator: authenticator, clipboard: clipboard)
        try KeychainStore.save(CredentialRecord(kind: .apiKey, apiKey: "sk-abcdef1234"), for: accountID)

        let kind = try await service.copySecret(for: makeAccount())

        XCTAssertEqual(kind, .apiKey)
        XCTAssertEqual(clipboard.writes, ["sk-abcdef1234"])
        XCTAssertEqual(clipboard.clearCount, 0)
        XCTAssertEqual(authenticator.reasons, ["验证后复制该账号的密钥"])
    }

    func testCancelCopiesNothing() async throws {
        let authenticator = FakeAuthenticator(result: .failure(.cancelled))
        let clipboard = FakeClipboard()
        let service = makeService(authenticator: authenticator, clipboard: clipboard)
        try KeychainStore.save(CredentialRecord(kind: .apiKey, apiKey: "sk-abcdef1234"), for: accountID)

        do {
            _ = try await service.copySecret(for: makeAccount())
            XCTFail("取消验证时不应复制")
        } catch let error as CredentialCopyError {
            XCTAssertEqual(error, .cancelled)
            XCTAssertEqual(error.message, "已取消验证")
        }

        XCTAssertTrue(clipboard.writes.isEmpty)
        XCTAssertEqual(clipboard.clearCount, 0)
    }

    func testAuthenticationFailureCopiesNothing() async throws {
        let authenticator = FakeAuthenticator(result: .failure(.failed))
        let clipboard = FakeClipboard()
        let service = makeService(authenticator: authenticator, clipboard: clipboard)
        try KeychainStore.save(CredentialRecord(kind: .apiKey, apiKey: "sk-abcdef1234"), for: accountID)

        do {
            _ = try await service.copySecret(for: makeAccount())
            XCTFail("验证失败时不应复制")
        } catch let error as CredentialCopyError {
            XCTAssertEqual(error, .failed)
            XCTAssertEqual(error.message, "验证失败，请重试")
        }

        XCTAssertTrue(clipboard.writes.isEmpty)
    }

    func testMissingKeychainCredentialCopiesNothing() async throws {
        let clipboard = FakeClipboard()
        let service = makeService(clipboard: clipboard)

        do {
            _ = try await service.copySecret(for: makeAccount())
            XCTFail("没有凭证时不应复制")
        } catch let error as CredentialCopyError {
            XCTAssertEqual(error, .missingCredential)
        }

        XCTAssertTrue(clipboard.writes.isEmpty)
    }

    // MARK: - 自动清除

    func testAutoClearRemovesOurWrite() async throws {
        let clipboard = FakeClipboard()
        let service = makeService(clipboard: clipboard, autoClearDelay: .milliseconds(30))
        try KeychainStore.save(CredentialRecord(kind: .apiKey, apiKey: "sk-abcdef1234"), for: accountID)

        _ = try await service.copySecret(for: makeAccount())
        XCTAssertEqual(clipboard.clearCount, 0)

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(clipboard.clearCount, 1)
    }

    func testAutoClearSkipsWhenPasteboardChangedMeanwhile() async throws {
        let clipboard = FakeClipboard()
        let service = makeService(clipboard: clipboard, autoClearDelay: .milliseconds(30))
        try KeychainStore.save(CredentialRecord(kind: .apiKey, apiKey: "sk-abcdef1234"), for: accountID)

        _ = try await service.copySecret(for: makeAccount())
        clipboard.simulateExternalWrite()

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(clipboard.clearCount, 0, "剪贴板已被其他内容覆盖时不应清除")
    }

    // MARK: - 凭证类型

    func testOAuthAccountCopiesFullCredentialJSON() async throws {
        let clipboard = FakeClipboard()
        let service = makeService(clipboard: clipboard)
        let record = CredentialRecord(
            kind: .oauthJSON,
            accessToken: "access-token",
            refreshToken: "refresh-token",
            expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
            externalAccountID: "acct_123",
            idToken: "id-token",
            planHint: "pro"
        )
        try KeychainStore.save(record, for: accountID)

        let kind = try await service.copySecret(for: makeAccount(provider: .claude))

        XCTAssertEqual(kind, .oauthJSON)
        let json = try XCTUnwrap(clipboard.writes.first)
        let decoded = try JSONDecoder().decode(CredentialRecord.self, from: Data(json.utf8))
        XCTAssertEqual(decoded, record)
    }

    // MARK: - 工具

    private func makeService(
        authenticator: FakeAuthenticator = FakeAuthenticator(),
        clipboard: FakeClipboard = FakeClipboard(),
        autoClearDelay: Duration = .seconds(60)
    ) -> CredentialCopyService {
        CredentialCopyService(
            authenticator: authenticator,
            clipboard: clipboard,
            autoClearDelay: autoClearDelay
        )
    }

    private func makeAccount(provider: ProviderID = .deepseek) -> Account {
        Account(id: accountID, provider: provider, name: "测试账号")
    }
}

@MainActor
private final class FakeAuthenticator: Authenticating {
    private let result: Result<Void, CredentialCopyError>
    private(set) var reasons: [String] = []

    init(result: Result<Void, CredentialCopyError> = .success(())) {
        self.result = result
    }

    func authenticate(reason: String) async throws {
        reasons.append(reason)
        try result.get()
    }
}

@MainActor
private final class FakeClipboard: CredentialCopying {
    private(set) var changeCount = 0
    private(set) var writes: [String] = []
    private(set) var clearCount = 0

    func write(_ string: String) {
        writes.append(string)
        changeCount += 1
    }

    func clear() {
        clearCount += 1
        changeCount += 1
    }

    /// 模拟其他 App 或系统覆盖了剪贴板。
    func simulateExternalWrite() {
        changeCount += 1
    }
}
